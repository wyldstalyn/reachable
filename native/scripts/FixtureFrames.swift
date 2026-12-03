import Foundation
import AppKit
import ImageIO
import Vision

struct FixtureFrames {
    let open:CGImage, pinch:CGImage
    let openAnchor:CGPoint, pinchAnchor:CGPoint
    init(folder:URL) throws {
        func load(_ name:String)->CGImage {
            CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(folder.appendingPathComponent(name) as CFURL,nil)!,0,nil)!
        }
        open=load("synthetic-open-hand.png"); pinch=load("synthetic-pinch-hand.png")
        func anchor(_ image:CGImage)->CGPoint {
            var filter=HandGesture()
            let o=HandVision.observe(VNImageRequestHandler(cgImage:image,orientation:.up,options:[:]),time:1000,aspect:Double(image.width)/Double(image.height),mirror:false,gesture:&filter)
            precondition(o.thumb != nil && o.index != nil,"Vision could not find the synthetic hand: \(o.message)")
            return CGPoint(x:(o.thumb!.x+o.index!.x)/2,y:(o.thumb!.y+o.index!.y)/2)
        }
        openAnchor=anchor(open);pinchAnchor=anchor(pinch)
    }
    // Composes a synthetic camera frame for replay; does not read any real camera.
    func frame(pose:String,u:Double=0.5,v:Double=0.65,scale:Double=0.65,mirror:Bool=false)->CGImage {
        let context=CGContext(data:nil,width:640,height:480,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(CGColor(red:0.16,green:0.20,blue:0.26,alpha:1));context.fill(CGRect(x:0,y:0,width:640,height:480))
        if pose != "blank" {
            let image=pose=="open" ? open : pinch, anchor=pose=="open" ? openAnchor : pinchAnchor
            if mirror { context.translateBy(x:640,y:0); context.scaleBy(x:-1,y:1) }
            context.draw(image,in:CGRect(x:(u-anchor.x*scale)*640,y:(v-anchor.y*scale)*480,width:640*scale,height:480*scale))
        }
        return context.makeImage()!
    }
}
