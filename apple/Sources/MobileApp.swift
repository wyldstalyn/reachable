import SwiftUI
import SceneKit

@main struct ReachableAppleApp:App {
    #if os(visionOS)
    @StateObject private var hands=SpatialHands()
    #endif
    var body:some Scene {
        #if os(visionOS)
        WindowGroup {OperatorView().environmentObject(hands)}.defaultSize(width:1000,height:850)
        ImmersiveSpace(id:"spatial-hands") {SpatialStage().environmentObject(hands)}.immersionStyle(selection:.constant(.mixed),in:.mixed)
        #else
        WindowGroup {OperatorView()}
        #endif
    }
}

struct OperatorView:View {
    @StateObject private var model=OperatorModel()
    @StateObject private var robotVideo=RobotVideo()
    @State private var mode="touch"
    @State private var view="fpv"
    @State private var touchInProgress=false
    private enum RelayField:Hashable {case address,token}
    @FocusState private var relayFocus:RelayField?
    @Environment(\.scenePhase) private var phase
    #if os(visionOS)
    @EnvironmentObject private var hands:SpatialHands
    @Environment(\.openImmersiveSpace) private var openSpace
    @Environment(\.dismissImmersiveSpace) private var dismissSpace
    #endif
    #if os(iOS)
    @StateObject private var camera=PhoneCamera()
    @StateObject private var lidar=LiDARTarget()
    #endif
    var body:some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment:.leading,spacing:10) {
                    HStack { VStack(alignment:.leading) { Text("Reachable").font(.title.bold());Text("One operator. More ways to be there.").font(.subheadline) };Spacer();Text("SIMULATION\nMOTORS OFF").font(.caption.bold()).foregroundStyle(.green) }
                    Button("Stop simulation",role:.destructive) { model.stop("operator stop") }.buttonStyle(.borderedProminent).accessibilityIdentifier("stop")
                    Picker("Embodiment",selection:$model.selected) {Text("Reachy Mini").tag("reachy");Text("Autonomous Lamp").tag("lamp")}.pickerStyle(.segmented).onChange(of:model.selected) { _,_ in model.switchDevice();robotVideo.stop() }
                    Picker("View",selection:$view) {Text("Outside").tag("outside");Text("Robot FPV").tag("fpv");Text("Both").tag("both")}.pickerStyle(.segmented)
                    let layout=geometry.size.width<600 ? AnyLayout(VStackLayout(spacing:10)) : AnyLayout(HStackLayout(spacing:10))
                    layout {
                        if view != "fpv" { scene(false) }
                        if view != "outside" { scene(true) }
                    }
                    if let s=model.state {
                        Text(s.active ? "DRIVING · release to stop" : "STOPPED · hold or pinch to drive").font(.headline).foregroundStyle(s.active ? Color.green : Color.secondary).accessibilityIdentifier("command-state")
                        Text(s.aim.status.uppercased()).foregroundStyle(s.aim.reachable ? Color.secondary : Color.orange).accessibilityIdentifier("aim-status")
                        Text(String(format:"Requested %.1f° · command %.1f°",s.aim.requested.yaw*180 / .pi,s.aim.observed.yaw*180 / .pi)).font(.caption.monospaced()).accessibilityIdentifier("pose-readout")
                        Text("Target: \(s.intent.targetId)").font(.caption.monospaced()).accessibilityIdentifier("target-id")
                        Text("Last interruption: \(model.lastInterruption)").font(.caption).accessibilityIdentifier("interruption")
                        if !s.ignored.isEmpty { Text(s.ignored.joined(separator:"; ")).font(.caption) }
                    }
                    Picker("Input",selection:$mode) {
                        Text("Touch clutch").tag("touch")
                        #if os(iOS)
                        Text("Camera hand").tag("hand");Text("LiDAR target").tag("depth")
                        #else
                        Text("Spatial hand").tag("spatial")
                        #endif
                    }.pickerStyle(.segmented).onChange(of:mode) { _,_ in changeMode() }
                    Picker("Intent",selection:$model.handAction) {Text("Acknowledge").tag("acknowledge");Text("Direct attention").tag("direct")}.pickerStyle(.segmented).onChange(of:model.handAction) { _,_ in model.manualAction=model.handAction;model.stop("intent changed") }
                    if mode=="touch" {
                        Text("Select a target, then hold to aim. Release stops movement.").font(.callout)
                        HStack { Button("Visitor") {model.choose("visitor")};Button("Exhibit") {model.choose("exhibit")};Button("Limit test") {model.choose("edge")} }.buttonStyle(.bordered)
                    }
                    #if os(iOS)
                    if mode=="hand" {
                        Text("Show one whole open hand, pinch thumb + index, move, then release. Open again after switching robots.").font(.callout)
                        Picker("Camera",selection:$camera.selection) {ForEach(camera.devices,id:\.uniqueID) {Text($0.localizedName).tag($0.uniqueID)}}.onChange(of:camera.selection) {_,_ in if camera.requested {model.stop("camera changed");camera.stop()}}
                        ZStack {Color.black;PhonePreview(camera:camera).opacity(camera.visible ? 1 : 0);if camera.visible {fingertips}}.frame(height:260).clipShape(RoundedRectangle(cornerRadius:12))
                        Text(camera.status).font(.caption);Text(model.gestureStatus).font(.caption)
                        HStack {Button("Start camera") {model.stop("camera started");camera.start()};Button("Stop camera") {camera.stop();model.stop("camera stopped")}}.buttonStyle(.bordered)
                    }
                    if mode=="depth" {
                        Text("Tap a surface in your rear-camera view, then hold to aim. Depth is measured here; it is not registered to a remote robot's room.").font(.callout)
                        GeometryReader { g in
                            ZStack { DepthPreview(model:lidar);Text("＋").font(.largeTitle).foregroundStyle(.yellow).position(x:lidar.point.x*g.size.width,y:lidar.point.y*g.size.height) }
                            .contentShape(Rectangle()).gesture(SpatialTapGesture().onEnded { value in model.stop("depth target changed");lidar.point=CGPoint(x:value.location.x/g.size.width,y:value.location.y/g.size.height) })
                        }.frame(height:260).clipShape(RoundedRectangle(cornerRadius:12))
                        Text(lidar.supported ? "LiDAR scene depth supported" : "LiDAR unavailable · use touch or camera hand").font(.caption)
                        Text(lidar.status).font(.caption)
                        HStack {Button("Start LiDAR") {model.stop("LiDAR started");lidar.start()}.disabled(!lidar.supported);Button("Stop LiDAR") {lidar.stop();model.stop("LiDAR stopped")}}.buttonStyle(.bordered)
                    }
                    #else
                    if mode=="spatial" {
                        Text("Open your right hand, pinch, then move it to aim. Hand position maps to a virtual plane; this is not remote-world registration.").font(.callout)
                        Text(hands.supported ? hands.status : "Spatial hand tracking unavailable in this environment").font(.caption);Text(model.gestureStatus).font(.caption)
                        HStack {
                            Button("Start spatial hands") { Task {
                                await dismissSpace();model.stop("spatial input started")
                                switch await openSpace(id:"spatial-hands") {
                                case .opened: break
                                case .userCancelled: hands.stop();hands.status="Spatial space cancelled · start again when ready"
                                case .error: hands.stop();hands.status="Could not open spatial space · try again"
                                @unknown default: hands.stop();hands.status="Spatial space unavailable"
                                }
                            } }.disabled(!hands.supported)
                            Button("Stop spatial hands") {model.stop("spatial input stopped");hands.stop();Task {await dismissSpace()} }
                        }.buttonStyle(.bordered)
                    }
                    Text("Vision Pro uses system gaze and pinch for window controls, or authorized spatial right-hand tracking in a mixed immersive space. No passthrough camera access.").font(.caption)
                    #endif
                    Divider()
                    Text("ROBOT CAMERA · RECEIVE ONLY").font(.caption.bold())
                    if model.selected=="reachy" {
                        Text("Live robot footage is independent of the simulation above. Physical movement stays off. Start the FPV relay on your Mac, then enter its local address and session token.").font(.caption)
                        HStack {
                        TextField("Local relay: http://your-mac.local:8766",text:$robotVideo.address).textInputAutocapitalization(.never).autocorrectionDisabled().accessibilityIdentifier("relay-address").focused($relayFocus,equals:.address).submitLabel(.next).onSubmit {relayFocus = .token}
                            Button {robotVideo.stop();robotVideo.address="";relayFocus = .address} label: {Image(systemName:"xmark.circle.fill")}.accessibilityLabel("Clear relay address")
                        }
                        SecureField("Relay session token",text:$robotVideo.token).textInputAutocapitalization(.never).autocorrectionDisabled().accessibilityIdentifier("relay-token").focused($relayFocus,equals:.token).submitLabel(.done).onSubmit {relayFocus=nil}
                        if let image=robotVideo.image {Image(uiImage:image).resizable().scaledToFit().frame(maxHeight:260).accessibilityIdentifier("robot-video-image")}
                        Text(robotVideo.status).font(.caption).accessibilityIdentifier("robot-video-status")
                        HStack {Button("Start robot video") {relayFocus=nil;robotVideo.start()};Button("Stop robot video") {robotVideo.stop()}}.buttonStyle(.bordered)
                        Text("Trusted local network only. Token is kept in memory; video is not saved. This is not an internet remote-service connection.").font(.caption).foregroundStyle(.secondary)
                    } else {Text("Lamp camera not verified. The virtual aim view does not claim real lamp footage.").font(.caption)}
                    Text("Local simulation. No recording, uploads, physical motor connection or working remote deployment. Lamp optics and real robot camera calibration are unverified.").font(.caption).foregroundStyle(.secondary)
                }.padding().frame(maxWidth:1050).frame(maxWidth:.infinity)
            }
            .safeAreaInset(edge:.bottom) {
                if relayFocus == nil && (mode=="touch" || mode=="depth") {clutch.padding(.horizontal).padding(.vertical,8).background(.regularMaterial)}
            }
        }.onAppear {
            model.handControl=false;model.manualAction=model.handAction
            #if os(iOS)
            camera.onHand={ sample in if mode=="hand" && relayFocus == nil { model.acceptHand(sample) } }
            lidar.onTarget={ time,target in guard mode=="depth" && relayFocus == nil else{return};guard let target=target else {model.stop("depth unavailable");return};model.acceptTarget(time:time,target:target,targetId:"depth-target-01",held:model.held,source:"ios_lidar_target") }
            #endif
        }
        #if os(visionOS)
        .onReceive(hands.$hand) {sample in if mode=="spatial" && relayFocus == nil {model.acceptHand(sample)} }
        #endif
        .onChange(of:relayFocus) { _,field in
            if field != nil {
                touchInProgress=false
                model.stop("editing video connection")
            }
        }.onChange(of:phase) { _,value in
            if value != .active {model.stop("inactive")}
            // System camera/AR permission prompts briefly make a scene inactive.
            // Keep their pending request alive, but never allow inactive input.
            if value == .background {stopInputs()}
        }.onDisappear {stopInputs()}
    }
    private var clutch:some View {
        Text(model.held ? "DRIVING · RELEASE TO STOP" : "HOLD TO DRIVE SIMULATION").font(.headline).frame(maxWidth:.infinity,minHeight:60).background(model.held ? Color.green.opacity(0.4) : Color.blue.opacity(0.2),in:RoundedRectangle(cornerRadius:14)).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance:0).onChanged { _ in if !touchInProgress {touchInProgress=true;model.held=true} }.onEnded { _ in touchInProgress=false;model.stop("released") }).accessibilityIdentifier("clutch")
    }
    private func scene(_ fpv:Bool)->some View {
        VStack(alignment:.leading) {
            Text(fpv ? (model.selected=="reachy" ? "ROBOT FPV · SIMULATED" : "LAMP AIM · VIRTUAL") : "OUTSIDE VIEW").font(.caption.bold())
            ZStack { SceneView(scene:model.simulation.scene,pointOfView:fpv ? model.simulation.fpvCamera : model.simulation.camera,options:[]).accessibilityHidden(true);if fpv {Text("＋").font(.title).foregroundStyle(.white).allowsHitTesting(false)} }.frame(height:200).clipShape(RoundedRectangle(cornerRadius:12))
        }.frame(maxWidth:.infinity)
    }
    private func stopInputs() {
        model.stop("inactive");touchInProgress=false;robotVideo.stop()
        #if os(iOS)
        camera.stop();lidar.stop()
        #else
        hands.stop()
        #endif
    }
    private func changeMode() {
        stopInputs();model.handControl=mode != "touch"
        #if os(visionOS)
        if mode != "spatial" {Task {await dismissSpace()} }
        #endif
    }
    #if os(iOS)
    private var fingertips:some View {
        GeometryReader { g in
            if let a=camera.hand.thumb,let b=camera.hand.index,ProcessInfo.processInfo.systemUptime*1000-camera.hand.time<200 {
                let w=min(g.size.width,g.size.height*camera.hand.aspect),h=w/camera.hand.aspect,ox=(g.size.width-w)/2,oy=(g.size.height-h)/2
                Circle().fill(.yellow).frame(width:10,height:10).position(x:ox+a.x*w,y:oy+(1-a.y)*h)
                Circle().fill(camera.hand.phase=="pinched" ? .green : .yellow).frame(width:10,height:10).position(x:ox+b.x*w,y:oy+(1-b.y)*h)
            }
        }.allowsHitTesting(false)
    }
    #endif
}
