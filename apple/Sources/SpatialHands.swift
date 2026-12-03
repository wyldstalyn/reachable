#if os(visionOS)
import SwiftUI
import ARKit
import RealityKit
import QuartzCore

@MainActor final class SpatialHands:ObservableObject {
    @Published var status="Spatial hands off"
    @Published var hand=HandObservation.lost(0,"Open right hand, then pinch")
    @Published var active=false
    var supported:Bool {HandTrackingProvider.isSupported && WorldTrackingProvider.isSupported}
    private var session:ARKitSession?
    private var filter=SpatialGesture()
    func stop() {session?.stop();session=nil;active=false;filter.reset();hand = .lost(ProcessInfo.processInfo.systemUptime*1000,"Spatial hands stopped");status="Spatial hands off"}
    func run() async {
        stop()
        guard supported else {status="Spatial hand tracking unavailable in this environment";return}
        let current=ARKitSession(),hands=HandTrackingProvider(),world=WorldTrackingProvider()
        session=current
        let permissions=await current.requestAuthorization(for:[.handTracking,.worldSensing])
        guard session === current else{return}
        guard permissions.values.allSatisfy({$0 == .allowed}) else {stop();status="Hand/world permission not granted";return}
        do {
            try await current.run([hands,world]);active=true;status="LIVE right-hand tracking · virtual target plane"
            for await update in hands.anchorUpdates {
                guard session === current,!Task.isCancelled else{return}
                let anchor=update.anchor
                guard anchor.chirality == .right else {continue}
                let now=ProcessInfo.processInfo.systemUptime*1000
                guard anchor.isTracked,let skeleton=anchor.handSkeleton,let device=world.queryDeviceAnchor(atTimestamp:update.timestamp),device.isTracked else {filter.reset();hand = .lost(now,"Tracking lost · open right hand");continue}
                let names:[HandSkeleton.JointName]=[.thumbTip,.indexFingerTip,.wrist,.indexFingerKnuckle,.littleFingerKnuckle]
                let joints=names.map{skeleton.joint($0)}
                guard joints.allSatisfy(\.isTracked) else {filter.reset();hand = .lost(now,"Hand joints uncertain");continue}
                let fromWorld=simd_inverse(device.originFromAnchorTransform)
                let points=joints.map { j -> SIMD3<Float> in let p=(fromWorld*anchor.originFromAnchorTransform*j.anchorFromJointTransform).columns.3;return SIMD3(p.x,p.y,p.z) }
                hand=filter.update(time:now-(CACurrentMediaTime()-update.timestamp)*1000,points:points)
            }
            if session === current {stop();status="Spatial tracking ended · start again"}
        } catch {stop();status="Spatial tracking unavailable: \(error.localizedDescription)"}
    }
}
struct SpatialStage:View {
    @EnvironmentObject var hands:SpatialHands
    var body:some View {RealityView { _ in }.task {await hands.run()}.onDisappear {hands.stop()} }
}
#endif
