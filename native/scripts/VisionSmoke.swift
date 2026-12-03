import Foundation
import AVFoundation
import CoreGraphics
import ImageIO

@main struct VisionSmoke {
    static func main() throws {
        let tracker=HandTracker(), source=UUID()
        tracker.configure(enabled:true,mirror:false,source:source)
        var observations=[HandObservation]()
        tracker.onObservation={ observations.append($0) }
        func waitForResult(_ before:Int) {
            let deadline=Date().addingTimeInterval(45)
            while observations.count==before && Date()<deadline { RunLoop.current.run(until:Date().addingTimeInterval(0.05)) }
            precondition(observations.count>before,"Vision did not return")
            precondition(!observations.last!.message.contains("unavailable"),observations.last!.message)
        }
        var buffer:CVPixelBuffer?
        precondition(CVPixelBufferCreate(kCFAllocatorDefault,640,480,kCVPixelFormatType_32BGRA,nil,&buffer)==kCVReturnSuccess)
        CVPixelBufferLockBaseAddress(buffer!,[])
        memset(CVPixelBufferGetBaseAddress(buffer!),0,CVPixelBufferGetDataSize(buffer!))
        CVPixelBufferUnlockBaseAddress(buffer!,[])
        print("Vision smoke: native pixel input"); fflush(stdout)
        tracker.pixels(buffer!,time:ProcessInfo.processInfo.systemUptime*1000,source:source)
        waitForResult(0)
        // Warm-up may exceed the control budget; repeat on a fresh synthetic frame.
        RunLoop.current.run(until:Date().addingTimeInterval(0.1))
        let before=observations.count
        tracker.pixels(buffer!,time:ProcessInfo.processInfo.systemUptime*1000,source:source)
        waitForResult(before)
        precondition(observations.last!.phase=="lost")
        precondition(observations.last!.message.hasPrefix("No hand"),"Warmed pixel inference exceeded the 200 ms control budget")
        print("Warmed pixel delivery ms:",Int(ProcessInfo.processInfo.systemUptime*1000-observations.last!.time)); fflush(stdout)
        let context=CGContext(data:nil,width:640,height:480,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(CGColor(gray:0,alpha:1)); context.fill(CGRect(x:0,y:0,width:640,height:480))
        let jpeg=NSMutableData(), destination=CGImageDestinationCreateWithData(jpeg,"public.jpeg" as CFString,1,nil)!
        CGImageDestinationAddImage(destination,context.makeImage()!,nil); precondition(CGImageDestinationFinalize(destination))
        RunLoop.current.run(until:Date().addingTimeInterval(0.1))
        let prior=observations.count
        print("Vision smoke: JPEG input"); fflush(stdout)
        tracker.jpeg(jpeg as Data,time:ProcessInfo.processInfo.systemUptime*1000,source:source)
        waitForResult(prior); precondition(observations.last!.phase=="lost")
        precondition(observations.last!.message.hasPrefix("No hand"),"JPEG inference exceeded the 200 ms control budget")
        print("JPEG delivery ms:",Int(ProcessInfo.processInfo.systemUptime*1000-observations.last!.time)); fflush(stdout)
        let nextSource=UUID(); tracker.configure(enabled:true,mirror:true,source:nextSource)
        let stopped=observations.count
        tracker.pixels(buffer!,time:ProcessInfo.processInfo.systemUptime*1000,source:source)
        RunLoop.current.run(until:Date().addingTimeInterval(0.25))
        precondition(observations.count==stopped,"Old camera source was accepted")
        tracker.configure(enabled:false,mirror:false,source:nextSource)
        let disabled=observations.count
        tracker.pixels(buffer!,time:ProcessInfo.processInfo.systemUptime*1000,source:nextSource)
        RunLoop.current.run(until:Date().addingTimeInterval(0.25))
        precondition(observations.count==disabled,"Disabled detector accepted a frame")
        print("PASS: real Vision runtime on synthetic blank pixel and JPEG inputs; no hand means no drive; retired camera source and disabled tracking reject frames. No live hand recognition claimed.")
    }
}
