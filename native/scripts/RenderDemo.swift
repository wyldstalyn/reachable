import Foundation
import AppKit
import SceneKit
import Metal
import AVFoundation
import Vision

@main struct RenderDemo {
    struct Beat { var pose:String; var u:Double; var scale:Double=0.65; var title:String; var detail:String; var paused:Bool=false }
    static func beat(_ t:Double)->Beat {
        switch t {
        case ..<3: return Beat(pose:"open",u:0.3,title:"1. Show one open hand",detail:"Keep the whole hand visible. Opening your fingers arms the clutch.")
        case ..<5: return Beat(pose:"pinch",u:0.3,title:"2. Pinch thumb and index",detail:"Hold the pinch. Reachy aims and gives one small antenna acknowledgement.")
        case ..<9: return Beat(pose:"pinch",u:0.3+(t-5)/4*0.42,title:"3. Move while holding the pinch",detail:"Your pinch position moves a virtual attention target in front of Reachy.")
        case ..<11: return Beat(pose:"open",u:0.72-(t-9)*0.2,title:"4. Open your fingers to stop",detail:"The commanded pose freezes, even while the open hand moves.")
        case ..<12: return Beat(pose:"open",u:0.6,title:"Choose Direct attention",detail:"Aim without an acknowledgement. Open your hand after changing intent.")
        case ..<14: return Beat(pose:"pinch",u:0.6,title:"Pinch again to aim",detail:"The same deliberate clutch applies to the new intent.")
        case ..<17: return Beat(pose:"pinch",u:0.6,title:"5. Switch to the lamp while pinched",detail:"The target is retained, but the new embodiment stays stopped.")
        case ..<19: return Beat(pose:"open",u:0.6,title:"Open your hand to re-arm",detail:"Switching devices never transfers an already-held clutch.")
        case ..<24: return Beat(pose:"pinch",u:0.3+(t-19)/5*0.4,title:"6. Repeat the same pinch-and-aim routine",detail:"Separate lamp adapter. Same target semantics. No antenna capability.")
        case ..<28: return Beat(pose:"pinch",u:0.94,scale:0.5,title:"Aim beyond the lamp's range",detail:"UNREACHABLE stays visible. The command stops at the 30-degree yaw limit.")
        case ..<31: return Beat(pose:"blank",u:0.5,title:"Hand leaves the camera: stop",detail:"Missing landmarks stop movement. The camera is not allowed to guess.")
        case ..<34: return Beat(pose:"pinch",u:0.5,title:"A held pinch cannot restart motion",detail:"Bring the hand back open first, then make a fresh pinch.")
        case ..<35: return Beat(pose:"open",u:0.5,title:"Open to re-arm",detail:"This is the same recovery routine on every camera.")
        case ..<38: return Beat(pose:"pinch",u:0.5-(t-35)/3*0.2,title:"Pinch and continue",detail:"The lamp follows the target again, within its own bounded mapping.")
        case ..<41: return Beat(pose:"pinch",u:0.3,title:"Camera stream stalls: the watchdog stops motion",detail:"After the 200 ms freshness limit, the next simulation tick stops movement.",paused:true)
        case ..<44: return Beat(pose:"pinch",u:0.5,title:"Frames resume, but a held pinch stays stopped",detail:"Fresh video alone is not permission to move.")
        case ..<45: return Beat(pose:"open",u:0.5,title:"Open your hand once more",detail:"Release is always the first step after tracking or source interruption.")
        default: return Beat(pose:"pinch",u:0.5+(t-45)/3*0.15,title:"Ready for your own camera trial",detail:"Select Opal, MacBook or Reachy video. Same gesture; physical movement remains off.")
        }
    }
    static func main() throws {
        let resources=URL(fileURLWithPath:CommandLine.arguments[1]), fixtureFolder=URL(fileURLWithPath:CommandLine.arguments[2]), out=URL(fileURLWithPath:CommandLine.arguments[3])
        try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)
        let video=out.appendingPathComponent("reachable-pinch-demo.mp4")
        precondition(!FileManager.default.fileExists(atPath:video.path),"Use a new output folder; don't overwrite evidence")
        let frames=try FixtureFrames(folder:fixtureFolder)
        var now=1000.0, filter=HandGesture()
        let model=OperatorModel(resourceDirectory:resources,autoTick:false,clock:{now},isActive:{true})
        let renderer=SCNRenderer(device:MTLCreateSystemDefaultDevice(),options:nil)
        renderer.scene=model.simulation.scene;renderer.pointOfView=model.simulation.camera
        model.simulation.camera.camera?.fieldOfView=40
        model.simulation.camera.position=SCNVector3(0,1.0,1.9)
        model.simulation.camera.look(at:SCNVector3(0,0.18,0.3))
        let writer=try AVAssetWriter(outputURL:video,fileType:.mp4)
        let input=AVAssetWriterInput(mediaType:.video,outputSettings:[AVVideoCodecKey:AVVideoCodecType.h264,AVVideoWidthKey:1280,AVVideoHeightKey:720,AVVideoCompressionPropertiesKey:[AVVideoAverageBitRateKey:5_000_000,AVVideoMaxKeyFrameIntervalKey:30]])
        input.expectsMediaDataInRealTime=false;writer.add(input)
        let adaptor=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32ARGB,kCVPixelBufferWidthKey as String:1280,kCVPixelBufferHeightKey as String:720,kCVPixelBufferCGImageCompatibilityKey as String:true,kCVPixelBufferCGBitmapContextCompatibilityKey as String:true])
        precondition(writer.startWriting(),writer.error?.localizedDescription ?? "Cannot start video")
        writer.startSession(atSourceTime:.zero)
        var image=frames.frame(pose:"open",u:0.3), observation=HandObservation.lost(0,""), trace=[[String:Any]](), proofs=[String]()
        var releasePose=[Double](), switchPose=[Double](), lostPose=[Double](), stalePose=[Double]()
        let teal=NSColor(calibratedRed:0.36,green:0.91,blue:0.70,alpha:1), amber=NSColor.systemOrange
        func text(_ s:String,_ x:Double,_ y:Double,_ width:Double,_ size:Double,_ color:NSColor = .white,_ bold:Bool=false) {
            let style=NSMutableParagraphStyle();style.lineBreakMode = .byWordWrapping
            (s as NSString).draw(in:NSRect(x:x,y:y,width:width,height:size*2.7),withAttributes:[.font:NSFont.systemFont(ofSize:size,weight:bold ? .bold : .regular),.foregroundColor:color,.paragraphStyle:style])
        }
        func proof(_ condition:Bool,_ label:String) { precondition(condition,label);proofs.append(label) }
        for f in 0..<(48*30) {
            try autoreleasepool {
                let t=Double(f)/30, cue=beat(t);now=1000+t*1000
                if f==11*30 { model.handAction="direct"; model.stop("intent changed") }
                if f==14*30 { model.selected="lamp";model.switchDevice();switchPose=model.state!.pose }
                model.tick()
                if f%3==0 && !cue.paused {
                    image=frames.frame(pose:cue.pose,u:cue.u,scale:cue.scale)
                    let start=ProcessInfo.processInfo.systemUptime
                    observation=HandVision.observe(VNImageRequestHandler(cgImage:image,orientation:.up,options:[:]),time:now,aspect:4/3,mirror:false,gesture:&filter)
                    let latency=(ProcessInfo.processInfo.systemUptime-start)*1000
                    model.acceptHand(observation)
                    let state=try JSONSerialization.jsonObject(with:Data(model.context.objectForKeyedSubscript("inspectState").call(withArguments:[])!.toString()!.utf8))
                    trace.append(["input":"AI-generated camera frames; offline replay clock","timeMs":t*1000,"phase":observation.phase,"inferenceMs":latency,"state":state])
                }
                let s=model.state!
                precondition(!s.hardware,"Physical output must remain off")
                if f==4*30 { proof(s.active && s.device=="reachy","Vision pinch drives Reachy") }
                if f==9*30+6 { releasePose=s.pose;proof(!s.active,"Open hand releases") }
                if f==10*30 { proof(s.pose==releasePose,"Released pose stays frozen while hand moves") }
                if f==15*30 { proof(!s.active && s.pose==switchPose && s.intent.targetId=="camera-aim-01","Switch while pinched preserves target and blocks movement") }
                if f==20*30 { proof(s.active && s.device=="lamp","Fresh open then pinch drives Lamp") }
                if f==27*30 { proof(s.aim.status=="unreachable" && s.pose[0]<=0.523599,"Lamp remains bounded and unreachable") }
                if f==29*30 { lostPose=s.pose;proof(!s.active,"No hand stops movement") }
                if f==32*30 { proof(!s.active && s.pose==lostPose,"Returning pinched cannot rearm") }
                if f==36*30 { proof(s.active,"Open and pinch recover tracking") }
                if f==39*30 { stalePose=s.pose;proof(!s.active,"No new observations triggers watchdog") }
                if f==42*30 { proof(!s.active && s.pose==stalePose,"Resumed held input stays stopped") }
                if f==46*30 { proof(s.active,"Fresh release and pinch recover from stall") }
                while !input.isReadyForMoreMediaData { RunLoop.current.run(until:Date().addingTimeInterval(0.005)) }
                var pixel:CVPixelBuffer?;precondition(CVPixelBufferPoolCreatePixelBuffer(nil,adaptor.pixelBufferPool!,&pixel)==kCVReturnSuccess)
                CVPixelBufferLockBaseAddress(pixel!,[])
                let cg=CGContext(data:CVPixelBufferGetBaseAddress(pixel!),width:1280,height:720,bitsPerComponent:8,bytesPerRow:CVPixelBufferGetBytesPerRow(pixel!),space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipFirst.rawValue)!
                NSGraphicsContext.saveGraphicsState();NSGraphicsContext.current=NSGraphicsContext(cgContext:cg,flipped:false)
                NSColor(calibratedRed:0.035,green:0.065,blue:0.09,alpha:1).setFill();NSRect(x:0,y:0,width:1280,height:720).fill()
                text("Reachable",40,615,600,36,.white,true)
                text("One operator. More ways to be there.",42,619,650,17,.lightGray)
                text("SYNTHETIC HAND TEST  •  HARDWARE OFF",790,661,460,15,teal,true)
                text(String(format:"%02d:%02d / 00:48",Int(t)/60,Int(t)%60),1080,623,165,17,.lightGray)
                text("ARTIFICIAL CAMERA INPUT",40,589,500,14,.lightGray,true)
                text(s.device=="reachy" ? "REACHY MINI SIMULATION" : "AUTONOMOUS LAMP SIMULATION",560,589,680,14,.lightGray,true)
                NSImage(cgImage:image,size:NSSize(width:640,height:480)).draw(in:NSRect(x:40,y:230,width:480,height:360))
                renderer.snapshot(atTime:t,with:CGSize(width:680,height:360),antialiasingMode:.multisampling4X).draw(in:NSRect(x:560,y:230,width:680,height:360))
                text("Dot = requested target, in front of the robot",580,237,640,14,.lightGray)
                if let thumb=observation.thumb,let index=observation.index,!cue.paused {
                    let a=NSPoint(x:40+thumb.x*480,y:230+thumb.y*360),b=NSPoint(x:40+index.x*480,y:230+index.y*360)
                    (observation.phase=="pinched" ? teal : NSColor.systemYellow).setStroke();let path=NSBezierPath();path.lineWidth=3;path.move(to:a);path.line(to:b);path.stroke()
                    NSColor.systemYellow.setFill();NSBezierPath(ovalIn:NSRect(x:a.x-5,y:a.y-5,width:10,height:10)).fill();NSBezierPath(ovalIn:NSRect(x:b.x-5,y:b.y-5,width:10,height:10)).fill()
                }
                text(cue.paused ? "FRAME DELIVERY PAUSED" : observation.phase.uppercased(),40,192,500,18,cue.paused ? amber : teal,true)
                text(s.active ? "PINCH DRIVING" : "STOPPED",560,192,240,18,s.active ? teal : .lightGray,true)
                text(s.aim.status.uppercased(),850,192,390,18,s.aim.reachable ? .lightGray : amber,true)
                text(String(format:"Requested yaw %.1f°  /  commanded %.1f°",s.aim.requested.yaw*180 / .pi,s.aim.observed.yaw*180 / .pi),560,167,680,15,.lightGray)
                text(cue.title,40,105,1200,27,.white,true)
                text(cue.detail,40,74,1200,17,.lightGray)
                text("Generated images → real Vision detector → shared gesture/control code → native simulation.",40,30,1200,14,teal)
                text("Offline instructional replay. No live webcam, real robot movement or measured 3D depth.",40,10,1200,13,.lightGray)
                NSGraphicsContext.restoreGraphicsState();CVPixelBufferUnlockBaseAddress(pixel!,[])
                precondition(adaptor.append(pixel!,withPresentationTime:CMTime(value:Int64(f),timescale:30)),writer.error?.localizedDescription ?? "Video append failed")
                if f%150==0 { print("Rendered \(Int(t))/48 seconds; \(observation.phase); \(s.device); \(s.aim.status)");fflush(stdout) }
            }
        }
        input.markAsFinished();let done=DispatchGroup();done.enter();writer.finishWriting { done.leave() };done.wait()
        precondition(writer.status == .completed,writer.error?.localizedDescription ?? "Video finish failed")
        let lines=try trace.map { String(data:try JSONSerialization.data(withJSONObject:$0,options:.sortedKeys),encoding:.utf8)! }.joined(separator:"\n")+"\n"
        try lines.write(to:out.appendingPathComponent("vision-demo-trace.jsonl"),atomically:true,encoding:.utf8)
        try JSONSerialization.data(withJSONObject:["video":video.lastPathComponent,"durationSeconds":48,"frames":1440,"input":"AI-generated hand imagery","clock":"offline replay, not real-time latency","physicalOutput":false,"proofs":proofs],options:[.prettyPrinted,.sortedKeys]).write(to:out.appendingPathComponent("demo-verification.json"))
        print("PASS: \(proofs.count) end-to-end assertions. Video: \(video.path)")
    }
}
