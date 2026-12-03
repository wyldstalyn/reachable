#if os(iOS)
import SwiftUI
import ARKit
import AVFoundation

final class LiDARTarget:NSObject,ObservableObject,ARSessionDelegate {
    let session=ARSession()
    let supported=ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth)
    @Published var status="LiDAR off"
    @Published var point=CGPoint(x:0.5,y:0.5)
    @Published var depth:Float?
    var onTarget:((Double,[Double]?)->Void)?
    private var generation=UUID(),running=false
    var viewport=CGSize(width:320,height:260),orientation:UIInterfaceOrientation = .portrait
    override init() { super.init();session.delegate=self }
    func stop() { running=false;generation=UUID();session.pause();depth=nil;status="LiDAR off";onTarget?(ProcessInfo.processInfo.systemUptime*1000,nil) }
    func start() {
        stop();guard supported else { status="LiDAR scene depth unsupported on this device/simulator";return }
        let token=generation
        AVCaptureDevice.requestAccess(for:.video) { allowed in DispatchQueue.main.async {
            guard self.generation==token else{return}
            guard allowed else {self.status="Camera permission denied";return}
            let config=ARWorldTrackingConfiguration();config.frameSemantics=[.sceneDepth]
            self.running=true;self.session.run(config);self.status="Waiting for LiDAR · tap a surface target"
        } }
    }
    func session(_ session:ARSession,didUpdate frame:ARFrame) {
        guard running else{return}
        let now=ProcessInfo.processInfo.systemUptime*1000
        guard case .normal=frame.camera.trackingState, let data=frame.sceneDepth,let confidence=data.confidenceMap else { depth=nil;status="Depth/tracking unavailable · simulation stopped";onTarget?(now,nil);return }
        let uv=point.applying(frame.displayTransform(for:orientation,viewportSize:viewport).inverted())
        guard (0...1).contains(uv.x),(0...1).contains(uv.y) else {onTarget?(now,nil);return}
        let map=data.depthMap,w=CVPixelBufferGetWidth(map),h=CVPixelBufferGetHeight(map)
        let x=min(w-1,Int(uv.x*Double(w))),y=min(h-1,Int(uv.y*Double(h)))
        CVPixelBufferLockBaseAddress(map,.readOnly);CVPixelBufferLockBaseAddress(confidence,.readOnly)
        let z=CVPixelBufferGetBaseAddress(map)!.advanced(by:y*CVPixelBufferGetBytesPerRow(map)).assumingMemoryBound(to:Float.self)[x]
        let quality=CVPixelBufferGetBaseAddress(confidence)!.advanced(by:y*CVPixelBufferGetBytesPerRow(confidence)).assumingMemoryBound(to:UInt8.self)[x]
        CVPixelBufferUnlockBaseAddress(confidence,.readOnly);CVPixelBufferUnlockBaseAddress(map,.readOnly)
        guard z.isFinite,z>=0.15,z<=3,quality>=1 else {depth=nil;status="Depth uncertain or outside 0.15–3 m · stopped";onTarget?(now,nil);return}
        let res=frame.camera.imageResolution
        guard let target=DepthProjection.target(uv:SIMD2(Float(uv.x),Float(uv.y)),depth:z,confidence:quality,intrinsics:frame.camera.intrinsics,imageSize:SIMD2(Float(res.width),Float(res.height)),camera:frame.camera.transform,view:frame.camera.viewMatrix(for:orientation)) else {depth=nil;onTarget?(now,nil);return}
        depth=z;status=String(format:"LIVE LiDAR %.2f m · operator-camera frame",z)
        onTarget?(frame.timestamp*1000,target)
    }
    func sessionWasInterrupted(_ session:ARSession) { depth=nil;status="AR interrupted · stopped";onTarget?(ProcessInfo.processInfo.systemUptime*1000,nil) }
    func session(_ session:ARSession,didFailWithError error:Error) {stop();status=error.localizedDescription}
}
struct DepthPreview:UIViewRepresentable {
    let model:LiDARTarget
    func makeUIView(context:Context)->View { let v=View();v.model=model;v.session=model.session;return v }
    func updateUIView(_ v:View,context:Context) {}
    final class View:ARSCNView {
        weak var model:LiDARTarget?
        override func layoutSubviews() { super.layoutSubviews();model?.viewport=bounds.size;model?.orientation=window?.windowScene?.interfaceOrientation ?? .portrait }
    }
}
#endif
