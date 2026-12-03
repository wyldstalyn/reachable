#if os(iOS)
import SwiftUI
import AVFoundation

final class PhoneCamera:NSObject,ObservableObject,AVCaptureVideoDataOutputSampleBufferDelegate {
    let session=AVCaptureSession(), tracker=HandTracker()
    private let queue=DispatchQueue(label:"reachable.phone.camera",qos:.userInitiated)
    private var generation=UUID(), captureToken=UUID()
    private var output:AVCaptureVideoDataOutput?
    private weak var preview:AVCaptureVideoPreviewLayer?
    private var coordinator:AVCaptureDevice.RotationCoordinator?
    private var rotationObservation:NSKeyValueObservation?
    private var rotationAngle:CGFloat=0
    private var lastFrameAt=0.0, startedAt=0.0
    private var watchdog:Timer?
    private var observers=[NSObjectProtocol]()
    @Published var status="Camera off · no recording"
    @Published var devices=[AVCaptureDevice]()
    @Published var selection=""
    @Published var hand=HandObservation.lost(0,"Show one open hand")
    @Published var mirror=true
    @Published private(set) var visible=false
    @Published private(set) var requested=false
    var onHand:((HandObservation)->Void)?
    override init() {
        super.init();refresh()
        tracker.onObservation={ [weak self] o in self?.hand=o;self?.onHand?(o) }
        for event in [AVCaptureDevice.wasConnectedNotification,AVCaptureDevice.wasDisconnectedNotification] {
            observers.append(NotificationCenter.default.addObserver(forName:event,object:nil,queue:.main) { [weak self] _ in self?.refresh() })
        }
        observers.append(NotificationCenter.default.addObserver(forName:AVCaptureSession.wasInterruptedNotification,object:session,queue:.main) { [weak self] _ in
            guard let self=self,self.requested else{return};self.stop();self.status="Camera interrupted · start again and open your hand"
        })
        observers.append(NotificationCenter.default.addObserver(forName:AVCaptureSession.runtimeErrorNotification,object:session,queue:.main) { [weak self] note in
            guard let self=self,self.requested else{return};self.stop();self.status="Camera error · \((note.userInfo?[AVCaptureSessionErrorKey] as? Error)?.localizedDescription ?? "try another camera")"
        })
        watchdog=Timer.scheduledTimer(withTimeInterval:0.25,repeats:true) { [weak self] _ in
            guard let self=self,self.requested else{return}
            let now=ProcessInfo.processInfo.systemUptime
            if self.visible && now-self.lastFrameAt>1.5 {self.visible=false;self.status="Camera frames stale · simulation stopped"}
            if self.lastFrameAt<self.startedAt && now-self.startedAt>5 {self.status="Waiting for camera frames · check connection or restart"}
        }
    }
    deinit {watchdog?.invalidate();observers.forEach {NotificationCenter.default.removeObserver($0)}}
    func refresh() {
        let next=AVCaptureDevice.DiscoverySession(deviceTypes:[.builtInWideAngleCamera,.external],mediaType:.video,position:.unspecified).devices
        let disconnected=requested && !next.contains(where:{$0.uniqueID==selection})
        if disconnected {stop()}
        devices=next
        if !devices.contains(where:{$0.uniqueID==selection}) {selection=(devices.first(where:{$0.position == .front}) ?? devices.first)?.uniqueID ?? ""}
        if disconnected {status="Selected camera disconnected · choose a camera and start again"}
    }
    func stop() {
        requested=false;visible=false;generation=UUID();rotationObservation=nil;coordinator=nil
        tracker.configure(enabled:false,mirror:mirror,source:generation)
        queue.async {self.output=nil;self.session.stopRunning();self.session.beginConfiguration();self.session.inputs.forEach {self.session.removeInput($0)};self.session.outputs.forEach {self.session.removeOutput($0)};self.session.commitConfiguration()}
        status="Camera off · no recording"
    }
    func attachPreview(_ layer:AVCaptureVideoPreviewLayer) {preview=layer;applyPreviewRotation()}
    func applyPreviewRotation() {
        guard let c=preview?.connection else{return}
        if c.isVideoRotationAngleSupported(rotationAngle) {c.videoRotationAngle=rotationAngle}
        if c.isVideoMirroringSupported {c.automaticallyAdjustsVideoMirroring=false;c.isVideoMirrored=mirror}
    }
    private func rotate(_ angle:CGFloat,token:UUID) {
        // Analyze exactly the orientation displayed in the view, in quarter turns.
        // This is an on-screen hand tracker, not a movie writer. Avoid resetting
        // the clutch for tiny horizon corrections while a camera is stationary.
        let next=CGFloat(CameraOrientation.quarterTurn(Double(angle)))
        guard requested,generation==token,next != rotationAngle else {applyPreviewRotation();return}
        rotationAngle=next;visible=false;applyPreviewRotation()
        tracker.configure(enabled:false,mirror:mirror,source:token)
        queue.async {
            if let c=self.output?.connection(with:.video) {
                guard c.isVideoRotationAngleSupported(next) else {
                    DispatchQueue.main.async {guard self.generation==token else{return};self.stop();self.status="Camera rotation unsupported · restart in another orientation"}
                    return
                }
                c.videoRotationAngle=next
            }
            DispatchQueue.main.async {
                guard self.requested,self.generation==token else{return}
                self.tracker.configure(enabled:true,mirror:self.mirror,source:token)
                self.status="Camera orientation changed · open hand to re-arm"
            }
        }
    }
    func start() {
        stop();refresh();let token=generation
        guard let device=devices.first(where:{$0.uniqueID==selection}) else {status="No camera available on this device/simulator";return}
        requested=true;startedAt=0;lastFrameAt=0
        status="Requesting camera permission"
        AVCaptureDevice.requestAccess(for:.video) { allowed in DispatchQueue.main.async {
            guard self.generation==token,self.requested else{return}
            guard allowed else {self.stop();self.status="Camera permission denied · enable in Settings";return}
            self.startedAt=ProcessInfo.processInfo.systemUptime
            self.mirror=device.position == .front
            let rotation=AVCaptureDevice.RotationCoordinator(device:device,previewLayer:self.preview)
            self.coordinator=rotation
            self.rotationAngle=CGFloat(CameraOrientation.quarterTurn(Double(rotation.videoRotationAngleForHorizonLevelPreview)))
            let initialAngle=self.rotationAngle
            self.rotationObservation=rotation.observe(\.videoRotationAngleForHorizonLevelPreview,options:[.new]) { [weak self] value,_ in self?.rotate(value.videoRotationAngleForHorizonLevelPreview,token:token) }
            self.applyPreviewRotation()
            self.tracker.configure(enabled:true,mirror:self.mirror,source:token)
            self.status="Starting camera · open hand to arm"
            self.queue.async {
                do {
                    let input=try AVCaptureDeviceInput(device:device), output=AVCaptureVideoDataOutput()
                    self.session.beginConfiguration()
                    guard self.session.canAddInput(input),self.session.canAddOutput(output) else {self.session.commitConfiguration();throw NSError(domain:"Camera",code:1,userInfo:[NSLocalizedDescriptionKey:"Camera unavailable"])}
                    self.session.addInput(input);self.session.addOutput(output)
                    if self.session.canSetSessionPreset(.vga640x480) {self.session.sessionPreset = .vga640x480}
                    output.alwaysDiscardsLateVideoFrames=true;output.setSampleBufferDelegate(self,queue:self.queue)
                    guard let c=output.connection(with:.video),c.isVideoRotationAngleSupported(initialAngle) else {
                        self.session.commitConfiguration();throw NSError(domain:"Camera",code:2,userInfo:[NSLocalizedDescriptionKey:"Camera rotation unsupported"])
                    }
                    c.videoRotationAngle=initialAngle
                    if c.isVideoMirroringSupported {c.automaticallyAdjustsVideoMirroring=false;c.isVideoMirrored=false}
                    self.session.commitConfiguration();self.output=output;self.captureToken=token;self.session.startRunning()
                } catch {DispatchQueue.main.async {guard self.generation==token else{return};self.stop();self.status=error.localizedDescription}}
            }
        } }
    }
    private var lastPublish=0.0
    func captureOutput(_ output:AVCaptureOutput,didOutput sampleBuffer:CMSampleBuffer,from connection:AVCaptureConnection) {
        guard self.output === output else{return}
        let now=ProcessInfo.processInfo.systemUptime,token=captureToken
        if let pixels=CMSampleBufferGetImageBuffer(sampleBuffer) {tracker.pixels(pixels,time:now*1000,source:token)}
        if now-lastPublish>0.25 {lastPublish=now;DispatchQueue.main.async {
            if self.generation==token,self.requested {
                self.lastFrameAt=now
                self.visible=ProcessInfo.processInfo.systemUptime-now<=1.5
                self.status=self.visible ? "LIVE camera · local analysis · nothing recorded" : "Camera frames stale · simulation stopped"
            }
        } }
    }
}
struct PhonePreview:UIViewRepresentable {
    let camera:PhoneCamera
    func makeUIView(context:Context)->Preview {let v=Preview();v.layerView.session=camera.session;camera.attachPreview(v.layerView);return v}
    func updateUIView(_ v:Preview,context:Context) {camera.applyPreviewRotation()}
    final class Preview:UIView {
        let layerView=AVCaptureVideoPreviewLayer()
        override init(frame:CGRect) {super.init(frame:frame);layerView.videoGravity = .resizeAspect;layer.addSublayer(layerView)}
        required init?(coder:NSCoder) {fatalError()}
        override func layoutSubviews() {super.layoutSubviews();layerView.frame=bounds}
    }
}
#endif
