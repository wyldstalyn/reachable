import SwiftUI
import AppKit
import SceneKit
import JavaScriptCore
import AVFoundation
import simd

final class CameraModel: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    @Published var frame: NSImage?
    @Published var status = "Camera off · nothing recorded"
    @Published var host = "reachy-mini.local"
    @Published var daemon = "Status not checked"
    @Published var webcamNames = [String]()
    @Published var webcamIndex = 0
    @Published var receivedFrames = 0
    @Published var localFrames = 0
    @Published var localVisible = false
    @Published var hand = HandObservation.lost(0,"Start a camera to track your hand")
    @Published var mirror = true
    let tracker=HandTracker()
    var onHand: ((HandObservation)->Void)?
    var trackingEnabled=true
    let capture=AVCaptureSession()
    var process: Process?
    var frameWatchdog: Timer?
    var lastFrame: TimeInterval = 0
    var started: TimeInterval = 0
    var cameras = [AVCaptureDevice]()
    private let queue=DispatchQueue(label:"reachable.camera")
    private var generation=UUID()
    private var captureGeneration: UUID?
    private var videoOutput:AVCaptureVideoDataOutput?
    private var localCount=0
    private var lastLocalPublish: TimeInterval=0
    private var localName=""
    private var localRequested=false
    private var lastLocalFrame: TimeInterval=0
    override init() {
        super.init()
        tracker.onObservation = { [weak self] sample in self?.hand=sample; self?.onHand?(sample) }
        tracker.configure(enabled:false,mirror:mirror,source:generation)
        refreshCameras()
        for event in [AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification] {
            NotificationCenter.default.addObserver(forName:event,object:nil,queue:.main) { [weak self] _ in self?.refreshCameras() }
        }
        NotificationCenter.default.addObserver(forName:AVCaptureSession.runtimeErrorNotification,object:capture,queue:.main) { [weak self] note in
            guard let self=self, self.localRequested else { return }
            self.stop(); self.status="Local camera error: \((note.userInfo?[AVCaptureSessionErrorKey] as? Error)?.localizedDescription ?? "try another camera")"
        }
        NotificationCenter.default.addObserver(forName:NSApplication.willTerminateNotification,object:nil,queue:.main) { [weak self] _ in self?.stop() }
        frameWatchdog=Timer.scheduledTimer(withTimeInterval:0.5,repeats:true) { [weak self] _ in
            guard let self=self else { return }
            let now=ProcessInfo.processInfo.systemUptime
            if self.localRequested && now-self.lastLocalFrame > 3 { self.localVisible=false; self.status="Waiting for local camera frames · check permission, connection or camera use by another app" }
            guard self.process != nil else { return }
            if self.frame != nil && now-self.lastFrame > 1.5 { self.frame=nil; self.status="STALE Reachy camera · waiting for a fresh frame" }
            if self.lastFrame < self.started && now-self.started > 20 { self.status="Reachy connected but no video frame received · stop/retry available" }
        }
    }
    func refreshCameras() {
        let selectedID=cameras.indices.contains(webcamIndex) ? cameras[webcamIndex].uniqueID : UserDefaults.standard.string(forKey:"localCameraID")
        func rank(_ device:AVCaptureDevice)->Int { device.isContinuityCamera ? 2 : device.deviceType == .builtInWideAngleCamera ? 0 : 1 }
        cameras=AVCaptureDevice.DiscoverySession(deviceTypes:[.builtInWideAngleCamera,.external,.continuityCamera],mediaType:.video,position:.unspecified).devices.sorted { rank($0) < rank($1) }
        if localRequested, let id=selectedID, !cameras.contains(where: { $0.uniqueID == id }) { stop(); status="Selected webcam disconnected · choose a camera and start again" }
        webcamIndex=cameras.firstIndex(where: { $0.uniqueID == selectedID }) ?? 0
        webcamNames=cameras.map(\.localizedName)
    }
    func stop() {
        generation=UUID(); localRequested=false; localVisible=false
        tracker.configure(enabled:false,mirror:mirror,source:generation)
        process?.terminate(); process=nil; frame=nil
        queue.async { self.captureGeneration=nil; self.videoOutput=nil; self.capture.stopRunning(); self.capture.beginConfiguration(); self.capture.inputs.forEach { self.capture.removeInput($0) }; self.capture.outputs.forEach { self.capture.removeOutput($0) }; self.capture.commitConfiguration() }
        status="Camera off · nothing recorded"
    }
    func webcam() {
        stop()
        refreshCameras()
        guard cameras.indices.contains(webcamIndex) else { status="No webcam detected · connect a USB camera or use this app on your MacBook"; return }
        let camera=cameras[webcamIndex], token=generation
        UserDefaults.standard.set(camera.uniqueID,forKey:"localCameraID")
        let authorization=AVCaptureDevice.authorizationStatus(for:.video)
        localFrames=0; status=authorization == .notDetermined ? "Requesting camera permission for \(camera.localizedName)…" : "Checking camera access for \(camera.localizedName)…"
        CameraAuthorization.video(status:authorization) { granted in DispatchQueue.main.async {
            guard self.generation == token else { return }
            guard granted else { self.status="Camera permission denied · enable Reachable in System Settings → Privacy & Security → Camera"; return }
            self.localRequested=true; self.lastLocalFrame=ProcessInfo.processInfo.systemUptime
            self.tracker.configure(enabled:self.trackingEnabled,mirror:self.mirror,source:token)
            self.status="Starting \(camera.localizedName)…"
            self.queue.async {
                do {
                    let input=try AVCaptureDeviceInput(device:camera)
                    self.capture.beginConfiguration()
                    guard self.capture.canAddInput(input) else { self.capture.commitConfiguration(); throw NSError(domain:"Reachable",code:1,userInfo:[NSLocalizedDescriptionKey:"Cannot open selected webcam"]) }
                    self.capture.addInput(input)
                    if self.capture.canSetSessionPreset(.hd1280x720) { self.capture.sessionPreset = .hd1280x720 }
                    let output=AVCaptureVideoDataOutput(); output.alwaysDiscardsLateVideoFrames=true
                    output.setSampleBufferDelegate(self,queue:self.queue)
                    guard self.capture.canAddOutput(output) else { self.capture.commitConfiguration(); throw NSError(domain:"Reachable",code:2,userInfo:[NSLocalizedDescriptionKey:"Cannot receive webcam frames"]) }
                    self.capture.addOutput(output); self.capture.commitConfiguration()
                    self.captureGeneration=token; self.videoOutput=output; self.localCount=0; self.lastLocalPublish=0; self.localName=camera.localizedName
                    self.capture.startRunning()
                } catch { DispatchQueue.main.async { guard self.generation == token else { return }; self.stop(); self.status=error.localizedDescription } }
            }
        } }
    }
    func captureOutput(_ output:AVCaptureOutput,didOutput sampleBuffer:CMSampleBuffer,from connection:AVCaptureConnection) {
        guard let token=captureGeneration,videoOutput === output else { return }
        localCount += 1
        let now=ProcessInfo.processInfo.systemUptime
        if let pixels=CMSampleBufferGetImageBuffer(sampleBuffer) { tracker.pixels(pixels,time:now*1000,source:token) }
        guard now-lastLocalPublish >= 0.5 else { return }
        lastLocalPublish=now
        let count=localCount, name=localName
        DispatchQueue.main.async {
            guard self.generation == token, self.localRequested else { return }
            self.localFrames=count; self.localVisible=true; self.lastLocalFrame=now
            self.status="LIVE local webcam: \(name) · \(count) frames received · no recording"
        }
        // Vision retains at most one in-flight frame; nothing is recorded.
    }
    func robot() {
        stop()
        let python=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/com.pollen-robotics.reachy-mini/apps_venv/bin/python")
        guard FileManager.default.isExecutableFile(atPath:python.path) else { status="Install Reachy Mini Control on this Mac first"; return }
        let p=Process(); p.executableURL=python; p.arguments=[Bundle.main.path(forResource:"reachy_camera",ofType:"py")!,"--host",host]
        let output=Pipe(); p.standardOutput=output
        // Diagnostic stderr contains pipeline messages, never frames or audio.
        let errors=Pipe(); p.standardError=errors
        errors.fileHandleForReading.readabilityHandler = { handle in
            let bytes=handle.availableData
            if bytes.isEmpty { handle.readabilityHandler=nil; return }
            if let text=String(data:bytes,encoding:.utf8) { print("Reachy media: \(text)") }
        }
        var buffer=Data()
        output.fileHandleForReading.readabilityHandler = { handle in
            let data=handle.availableData; if data.isEmpty { handle.readabilityHandler=nil; return }; buffer.append(data)
            while let nl=buffer.firstIndex(of:10) {
                let line=buffer.prefix(upTo:nl); buffer.removeSubrange(...nl)
                guard let item=(try? JSONSerialization.jsonObject(with:line)) as? [String:Any] else { continue }
                DispatchQueue.main.async {
                    guard self.process === p else { return }
                    if let b64=item["jpeg"] as? String, let bytes=Data(base64Encoded:b64), let image=NSImage(data:bytes) { self.frame=image; self.receivedFrames += 1; self.lastFrame=ProcessInfo.processInfo.systemUptime; self.status="LIVE Reachy camera · receive only · no recording"; self.tracker.jpeg(bytes,time:self.lastFrame*1000,source:self.generation) }
                    else if let error=item["message"] as? String { self.status="Camera unavailable: \(error)" }
                    else if item["event"] as? String == "stopped" { self.status="Reachy stream stopped"; self.frame=nil }
                }
            }
        }
        process=p; receivedFrames=0; started=ProcessInfo.processInfo.systemUptime; status="Connecting to Reachy's camera…"
        tracker.configure(enabled:trackingEnabled,mirror:mirror,source:generation)
        p.terminationHandler = { [weak self] ended in DispatchQueue.main.async {
            guard let self=self, self.process === ended else { return }
            self.process=nil; self.frame=nil
            if !self.status.hasPrefix("Camera unavailable:") { self.status="Reachy viewer exited (\(ended.terminationStatus))" }
        } }
        do { try p.run() } catch { process=nil; status=error.localizedDescription }
    }
    func checkStatus() {
        guard let u=URL(string:"http://\(host):8000/api/daemon/status") else { return }
        var request=URLRequest(url:u); request.timeoutInterval=5
        URLSession.shared.dataTask(with:request) { data,_,error in
            var text=error.map { "\(($0 as NSError).code): \($0.localizedDescription)" } ?? "Invalid response"
            if let data=data,let d=(try? JSONSerialization.jsonObject(with:data)) as? [String:Any] { text="\(d["robot_name"] ?? "Reachy") · \(d["state"] ?? "unknown") · simulation=\(d["simulation_enabled"] ?? "unknown") · SDK \(d["version"] ?? "unknown")" }
            DispatchQueue.main.async { self.daemon=text }
        }.resume()
    }
    func configureTracking(_ enabled:Bool) {
        trackingEnabled=enabled
        tracker.configure(enabled:enabled && (localRequested || process != nil),mirror:mirror,source:generation)
    }
}

struct HandOverlay: View {
    let hand:HandObservation
    var body:some View {
        GeometryReader { geometry in
            if let thumb=hand.thumb, let index=hand.index, ProcessInfo.processInfo.systemUptime*1000-hand.time<200 {
                let width=min(geometry.size.width,geometry.size.height*hand.aspect), height=width/hand.aspect
                let ox=(geometry.size.width-width)/2, oy=(geometry.size.height-height)/2
                let a=CGPoint(x:ox+thumb.x*width,y:oy+(1-thumb.y)*height), b=CGPoint(x:ox+index.x*width,y:oy+(1-index.y)*height)
                Path { p in p.move(to:a); p.addLine(to:b) }.stroke(hand.phase=="pinched" ? Color.green : Color.yellow,lineWidth:3)
                Circle().fill(.yellow).frame(width:10,height:10).position(a)
                Circle().fill(hand.phase=="pinched" ? .green : .yellow).frame(width:10,height:10).position(b)
            }
        }.allowsHitTesting(false)
    }
}

struct WebcamPreview: NSViewRepresentable {
    let session: AVCaptureSession
    func makeNSView(context:Context)->NSView { let v=PreviewView(); v.preview.session=session; return v }
    func updateNSView(_ view:NSView,context:Context) {
        if let connection=(view as? PreviewView)?.preview.connection, connection.isVideoMirroringSupported { connection.automaticallyAdjustsVideoMirroring=false; connection.isVideoMirrored=false }
    }
    final class PreviewView:NSView {
        let preview=AVCaptureVideoPreviewLayer()
        override init(frame:NSRect) { super.init(frame:frame); wantsLayer=true; preview.videoGravity = .resizeAspect; layer?.addSublayer(preview) }
        required init?(coder:NSCoder) { fatalError() }
        override func layout() { super.layout(); preview.frame=bounds }
    }
}

struct Clutch: NSViewRepresentable {
    let model: OperatorModel
    func makeNSView(context:Context)->HoldButton {
        let button=HoldButton(); button.model=model; button.title="Hold to drive simulation"; button.bezelStyle = .rounded
        button.setButtonType(.momentaryPushIn); button.font = .boldSystemFont(ofSize:16)
        return button
    }
    func updateNSView(_ view:HoldButton,context:Context) { view.title=model.held ? "DRIVING SIMULATION · release to stop" : "Hold to drive simulation" }
    final class HoldButton:NSButton {
        weak var model:OperatorModel?
        override func mouseDown(with event:NSEvent) {
            model?.held=true
            defer { model?.stop() }
            super.mouseDown(with:event)
        }
    }
}

struct ContentView: View {
    @StateObject var model=OperatorModel()
    @StateObject var camera=CameraModel()
    @StateObject var robotVideo=CameraModel()
    @State private var viewMode="both"
    private func scenePanel(_ firstPerson:Bool)->some View {
        VStack(alignment:.leading,spacing:6) {
            Text(firstPerson ? (model.selected == "reachy" ? "ROBOT FPV · SIMULATED" : "LAMP AIM VIEW · VIRTUAL") : "OUTSIDE VIEW").font(.caption.bold())
            ZStack {
                SceneView(scene:model.simulation.scene,pointOfView:firstPerson ? model.simulation.fpvCamera : model.simulation.camera,options:[])
                if firstPerson { Text("＋").font(.system(size:26,weight:.light)).foregroundStyle(.white.opacity(0.8)).allowsHitTesting(false).accessibilityHidden(true) }
            }.frame(height:280).clipShape(RoundedRectangle(cornerRadius:16))
        }.frame(maxWidth:.infinity)
    }
    var body: some View {
        ScrollView { VStack(alignment:.leading,spacing:14) {
            HStack { VStack(alignment:.leading) { Text("Reachable").font(.largeTitle.bold()); Text("One operator. More ways to be there.").foregroundStyle(.secondary) }; Spacer(); Text("LOCAL MAC PROTOTYPE · MOTOR OUTPUT OFF").font(.caption.bold()).foregroundStyle(.green) }
            Text("Start any camera → show one open hand → pinch thumb + index → move your hand to aim → release to stop. Select the lamp, open your hand, and repeat. Physical movement stays off.").font(.callout)
            HStack(alignment:.top,spacing:18) {
                VStack(alignment:.leading,spacing:12) {
                    Text("SIMULATION · native SceneKit · same bounded intent core").font(.caption.bold())
                    Picker("Simulation view",selection:$viewMode) { Text("Outside").tag("outside");Text("Robot FPV").tag("fpv");Text("Both").tag("both") }.pickerStyle(.segmented)
                    HStack(spacing:12) {
                        if viewMode != "fpv" { scenePanel(false) }
                        if viewMode != "outside" { scenePanel(true) }
                    }
                    Text(model.selected == "reachy" ? "FPV follows the simulated head. Crosshair = view center; dot = requested target. Real robot video is separate on the right." : "Virtual view follows commanded lamp aim. No physical lamp camera or optical calibration is verified.").font(.caption).foregroundStyle(.secondary)
                    Picker("Embodiment",selection:$model.selected) { Text("Reachy Mini").tag("reachy"); Text("Autonomous Lamp").tag("lamp") }.pickerStyle(.segmented).onChange(of:model.selected) { model.switchDevice();robotVideo.stop() }
                    Toggle("Camera pinch controls simulation",isOn:$model.handControl).onChange(of:model.handControl) { model.stop("control mode changed"); camera.configureTracking(model.handControl) }
                    if model.handControl {
                        Picker("Intent",selection:$model.handAction) { Text("Acknowledge").tag("acknowledge"); Text("Direct attention").tag("direct") }.pickerStyle(.segmented).onChange(of:model.handAction) { model.stop("intent changed") }
                        Text(model.gestureStatus).font(.headline)
                        Text(camera.hand.message).font(.caption).foregroundStyle(.secondary)
                    } else {
                        HStack { Button("1 · Visitor") { model.choose("visitor") }; Button("2 · Exhibit") { model.choose("exhibit") }; Button("Out of range") { model.choose("edge") } }
                        Clutch(model:model).frame(height:48)
                    }
                    HStack { Button("Cut input") { model.connected=false }; Button("Restore input") { model.connected=true; model.stop("input restored") }; Button("Stop simulation") { model.stop() } }
                    if let s=model.state {
                        Text("\(s.reason) · \(s.aim.status)").foregroundStyle(s.aim.reachable ? .green : .orange)
                        Text("\(s.intent.targetId) · \(s.intent.action) · \(s.intent.target.map { String(format:"%.2f",$0) }.joined(separator:", ")) m").font(.system(.caption,design:.monospaced))
                        Text(String(format:"Requested yaw %.3f / tilt %.3f · Command estimate %.3f / %.3f",s.aim.requested.yaw,s.aim.requested.tilt,s.aim.observed.yaw,s.aim.observed.tilt)).font(.system(.caption,design:.monospaced))
                        Text(s.ignored.isEmpty ? "No locomotion. Lamp optical aim uncalibrated. No hardware feedback in this scene." : s.ignored.joined(separator:"; ")).font(.caption).foregroundStyle(.secondary)
                    }
                }.frame(maxWidth:.infinity)
                VStack(alignment:.leading,spacing:12) {
                    Text("CAMERA INPUT · on-device hand tracking · simulation only").font(.caption.bold())
                    ZStack {
                        Color.black
                        WebcamPreview(session:camera.capture).opacity(camera.localVisible ? 1 : 0).scaleEffect(x:camera.mirror ? -1 : 1,y:1)
                        if let image=camera.frame { Image(nsImage:image).resizable().scaledToFit().scaleEffect(x:camera.mirror ? -1 : 1,y:1) }
                        if model.handControl { HandOverlay(hand:camera.hand) }
                    }.frame(height:240).clipShape(RoundedRectangle(cornerRadius:16))
                    Text(camera.status).font(.caption).textSelection(.enabled)
                    Toggle("Mirror camera and hand aim",isOn:$camera.mirror).onChange(of:camera.mirror) { model.stop("mirror changed"); camera.configureTracking(model.handControl) }
                    if camera.receivedFrames > 0 { Text("\(camera.receivedFrames) decoded Reachy frames this session · saved frames: 0").font(.caption).foregroundStyle(.secondary) }
                    TextField("Reachy hostname",text:$camera.host)
                    HStack { Button("Read Reachy status") { camera.checkStatus() }; Button("View Reachy camera") { camera.robot() } }
                    Text(camera.daemon).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                    Divider()
                    Picker("Local webcam",selection:$camera.webcamIndex) { ForEach(Array(camera.webcamNames.enumerated()),id:\.offset) { i,name in Text(name).tag(i) } }
                    HStack { Button("View local webcam") { camera.webcam() }; Button("Refresh cameras") { camera.refreshCameras() }; Button("Stop video") { camera.stop() } }
                    Text("Opal, MacBook and Reachy video use the same gesture. Pinch position maps onto a virtual plane 1 m ahead—not measured depth. No recording, uploads or physical motor connection.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    Divider()
                    Text("ROBOT CAMERA · RECEIVE ONLY").font(.headline)
                    if model.selected == "reachy" {
                        if let frame=robotVideo.frame {Image(nsImage:frame).resizable().scaledToFit().frame(height:200)}
                        Text(robotVideo.status).font(.caption)
                        TextField("Robot camera hostname",text:$robotVideo.host)
                        HStack {Button("Start robot FPV") {robotVideo.configureTracking(false);robotVideo.robot()};Button("Stop robot FPV") {robotVideo.stop()}}
                        Text("Receive only. Your webcam continues tracking your hand. This feed does not follow the simulated head because physical movement is off.").font(.caption).foregroundStyle(.secondary)
                    } else {Text("No verified lamp camera. The lamp aim view is virtual.").font(.caption)}
                    Divider()
                    Text("Autonomous Lamp").font(.headline)
                    Text("Simulator available. Physical lamp discovery and calibration pending. The lamp CLI is prepared separately; physical motion is disabled in this app.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    Divider()
                    Text("SPECS next: tracked target selection + deliberate pinch feed this same intent boundary. Desktop validation does not verify glasses.").font(.caption).fixedSize(horizontal:false,vertical:true)
                }.frame(width:370)
            }
        }.padding(24) }.frame(minWidth:1050,minHeight:760).onAppear { camera.onHand={ model.acceptHand($0) }; camera.configureTracking(model.handControl);robotVideo.configureTracking(false) }.onDisappear { model.stop(); camera.stop();robotVideo.stop() }
    }
}

@main struct ReachableApp: App {
    init() { NSApplication.shared.setActivationPolicy(.regular) }
    var body: some Scene { WindowGroup { ContentView() }.windowStyle(.titleBar) }
}
