import Foundation
import Vision
import AVFoundation
import ImageIO

final class HandTracker {
    var onObservation: ((HandObservation)->Void)?
    private let queue=DispatchQueue(label:"reachable.hand-vision",qos:.userInitiated)
    private let lock=NSLock()
    private var epoch=UUID(), processedEpoch=UUID()
    private var busy=false, enabled=false, mirror=false
    private var source=UUID()
    private var lastSubmitted=0.0
    private var gesture=HandGesture()
    func configure(enabled:Bool,mirror:Bool,source:UUID) {
        lock.lock(); epoch=UUID(); self.enabled=enabled; self.mirror=mirror; self.source=source; lock.unlock()
        onObservation?(.lost(ProcessInfo.processInfo.systemUptime*1000,"Open your hand to arm the simulation"))
    }
    func pixels(_ pixels:CVPixelBuffer,time:Double,source:UUID) {
        submit(time:time,aspect:{ Double(CVPixelBufferGetWidth(pixels))/Double(CVPixelBufferGetHeight(pixels)) },source:source) {
            VNImageRequestHandler(cvPixelBuffer:pixels,orientation:.up,options:[:])
        }
    }
    func jpeg(_ data:Data,time:Double,source:UUID) {
        // Gate first and inspect JPEG metadata on the inference queue. Doing this
        // before submit blocked the main thread even for frames we would drop.
        submit(time:time,aspect:{
            guard let imageSource=CGImageSourceCreateWithData(data as CFData,nil),
                  let properties=CGImageSourceCopyPropertiesAtIndex(imageSource,0,nil) as? [CFString:Any],
                  let width=properties[kCGImagePropertyPixelWidth] as? Double,
                  let height=properties[kCGImagePropertyPixelHeight] as? Double, height>0 else { return 0 }
            return width/height
        },source:source) { VNImageRequestHandler(data:data,orientation:.up,options:[:]) }
    }

    private func submit(time:Double,aspect:@escaping ()->Double,source:UUID,handler:@escaping ()->VNImageRequestHandler) {
        lock.lock()
        guard enabled, source==self.source, !busy, time-lastSubmitted>=65 else { lock.unlock(); return }
        let token=epoch, mirrored=mirror; busy=true; lastSubmitted=time; lock.unlock()
        queue.async {
            defer { self.lock.lock(); self.busy=false; self.lock.unlock() }
            if token != self.processedEpoch { self.gesture.reset(); self.processedEpoch=token }
            let frameAspect=aspect()
            var observation:HandObservation
            if frameAspect>0 {
                observation=HandVision.observe(handler(),time:time,aspect:frameAspect,mirror:mirrored,gesture:&self.gesture)
            } else { self.gesture.reset(); observation = .lost(time,"Invalid camera frame · open hand and retry") }
            if ProcessInfo.processInfo.systemUptime*1000-time>200 { self.gesture.reset(); observation = .lost(time,"Hand frame stale · open hand and retry") }
            let result=observation
            DispatchQueue.main.async {
                self.lock.lock(); let current=self.epoch==token && self.enabled; self.lock.unlock()
                if current {
                    let fresh=ProcessInfo.processInfo.systemUptime*1000-time<=200
                    self.onObservation?(fresh ? result : .lost(time,"Hand delivery stale · open hand and retry"))
                }
            }
        }
    }
}
