#if os(iOS)
import SwiftUI
import AVFoundation

final class PhoneCamera:NSObject,ObservableObject,AVCaptureVideoDataOutputSampleBufferDelegate {
    let session=AVCaptureSession(), tracker=HandTracker()
    private let queue=DispatchQueue(label:"reachable.phone.camera")
    private var generation=UUID(), captureToken=UUID()
    @Published var status="Camera off · no recording"
    @Published var devices=[AVCaptureDevice]()
    @Published var selection=""
    @Published var hand=HandObservation.lost(0,"Show one open hand")
    @Published var mirror=true
    var onHand:((HandObservation)->Void)?
    override init() {
        super.init();refresh()
        tracker.onObservation={ [weak self] o in self?.hand=o;self?.onHand?(o) }
    }
    func refresh() {
        devices=AVCaptureDevice.DiscoverySession(deviceTypes:[.builtInWideAngleCamera,.external],mediaType:.video,position:.unspecified).devices
        if !devices.contains(where:{$0.uniqueID==selection}) { selection=(devices.first(where:{$0.position == .front}) ?? devices.first)?.uniqueID ?? "" }
    }
    func stop() {
        generation=UUID();tracker.configure(enabled:false,mirror:mirror,source:generation)
        queue.async { self.session.stopRunning();self.session.beginConfiguration();self.session.inputs.forEach { self.session.removeInput($0) };self.session.outputs.forEach { self.session.removeOutput($0) };self.session.commitConfiguration() }
        status="Camera off · no recording"
    }
    func start() {
        stop();refresh();let token=generation
        guard let device=devices.first(where:{$0.uniqueID==selection}) else { status="No camera available on this device/simulator";return }
        status="Requesting camera permission"
        AVCaptureDevice.requestAccess(for:.video) { allowed in DispatchQueue.main.async {
            guard self.generation==token else { return }
            guard allowed else { self.status="Camera permission denied · enable in Settings";return }
            self.mirror=device.position == .front
            self.tracker.configure(enabled:true,mirror:self.mirror,source:token)
            self.status="Starting camera · open hand to arm"
            self.queue.async {
                do {
                    let input=try AVCaptureDeviceInput(device:device), output=AVCaptureVideoDataOutput()
                    self.session.beginConfiguration()
                    guard self.session.canAddInput(input),self.session.canAddOutput(output) else { self.session.commitConfiguration();throw NSError(domain:"Camera",code:1,userInfo:[NSLocalizedDescriptionKey:"Camera unavailable"]) }
                    self.session.addInput(input);self.session.addOutput(output)
                    if self.session.canSetSessionPreset(.vga640x480) { self.session.sessionPreset = .vga640x480 }
                    output.alwaysDiscardsLateVideoFrames=true
                    output.setSampleBufferDelegate(self,queue:self.queue)
                    if let c=output.connection(with:.video), c.isVideoRotationAngleSupported(90) { c.videoRotationAngle=90 }
                    self.session.commitConfiguration();self.captureToken=token;self.session.startRunning()
                } catch { DispatchQueue.main.async { guard self.generation==token else{return};self.stop();self.status=error.localizedDescription } }
            }
        } }
    }
    private var lastPublish=0.0
    func captureOutput(_ output:AVCaptureOutput,didOutput sampleBuffer:CMSampleBuffer,from connection:AVCaptureConnection) {
        let now=ProcessInfo.processInfo.systemUptime, token=captureToken
        if let pixels=CMSampleBufferGetImageBuffer(sampleBuffer) { tracker.pixels(pixels,time:now*1000,source:token) }
        if now-lastPublish>0.5 { lastPublish=now;DispatchQueue.main.async { if self.generation==token { self.status="LIVE camera · local analysis · nothing recorded" } } }
    }
}
struct PhonePreview:UIViewRepresentable {
    let camera:PhoneCamera
    func makeUIView(context:Context)->Preview { let v=Preview();v.layerView.session=camera.session;return v }
    func updateUIView(_ v:Preview,context:Context) {
        if let c=v.layerView.connection {
            if c.isVideoRotationAngleSupported(90) { c.videoRotationAngle=90 }
            if c.isVideoMirroringSupported { c.automaticallyAdjustsVideoMirroring=false;c.isVideoMirrored=camera.mirror }
        }
    }
    final class Preview:UIView {
        let layerView=AVCaptureVideoPreviewLayer()
        override init(frame:CGRect) { super.init(frame:frame);layerView.videoGravity = .resizeAspect;layer.addSublayer(layerView) }
        required init?(coder:NSCoder) { fatalError() }
        override func layoutSubviews() { super.layoutSubviews();layerView.frame=bounds }
    }
}
#endif
