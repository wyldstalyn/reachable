import Foundation
import AppKit
import AVFoundation
import ImageIO

@main struct StreamingTests {
    static func main() throws {
        let requestedHold=ProcessInfo.processInfo.environment["REACHABLE_STREAM_HOLD_SECONDS"]
        let sustainedHold=requestedHold.flatMap(Double.init)
        if let requestedHold=requestedHold {
            guard let seconds=sustainedHold, seconds.isFinite, seconds>=1, seconds<=300 else {
                fputs("REACHABLE_STREAM_HOLD_SECONDS must be a number from 1 through 300; got \(requestedHold)\n",stderr)
                exit(1)
            }
        }
        let resources=URL(fileURLWithPath:CommandLine.arguments[1]), fixtures=try FixtureFrames(folder:URL(fileURLWithPath:CommandLine.arguments[2]))
        var reports=[[String:Any]](), interrupted=false
        for kind in (CommandLine.arguments.count>4 ? [CommandLine.arguments[4]] : ["pixel-buffer","jpeg"]) {
            var prepared=[String:(CVPixelBuffer,Data)]()
            for pose in ["open","pinch","blank"] {
                let image=fixtures.frame(pose:pose,u:0.7)
                var buffer:CVPixelBuffer?
                precondition(CVPixelBufferCreate(nil,640,480,kCVPixelFormatType_32BGRA,nil,&buffer)==kCVReturnSuccess)
                CVPixelBufferLockBaseAddress(buffer!,[])
                let c=CGContext(data:CVPixelBufferGetBaseAddress(buffer!),width:640,height:480,bitsPerComponent:8,bytesPerRow:CVPixelBufferGetBytesPerRow(buffer!),space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipFirst.rawValue|CGBitmapInfo.byteOrder32Little.rawValue)!
                c.draw(image,in:CGRect(x:0,y:0,width:640,height:480));CVPixelBufferUnlockBaseAddress(buffer!,[])
                let data=NSMutableData(), d=CGImageDestinationCreateWithData(data,"public.jpeg" as CFString,1,nil)!
                CGImageDestinationAddImage(d,image,nil);precondition(CGImageDestinationFinalize(d))
                prepared[pose]=(buffer!,data as Data)
            }
            let model=OperatorModel(resourceDirectory:resources,autoTick:true,isActive:{true}), tracker=HandTracker(), source=UUID()
            var received=0, latencies=[Double](), phases=[String:Int](), trace=[[String:Any]]()
            var lastTime=0.0, stage="warm-up"
            tracker.onObservation={ o in
                received += 1;phases[o.phase,default:0] += 1
                if o.thumb != nil { latencies.append(ProcessInfo.processInfo.systemUptime*1000-o.time) }
                let before=model.state!.reason
                model.acceptHand(o)
                trace.append(["stage":stage,"device":model.state!.device,"time":o.time,"gap":o.time-lastTime,"age":ProcessInfo.processInfo.systemUptime*1000-o.time,"phase":o.phase,"before":before,"after":model.state!.reason,"active":model.state!.active,"ready":model.state!.ready,"gesture":model.gestureStatus])
                lastTime=o.time
            }
            func check(_ condition:Bool,_ message:String) {
                guard condition else {
                    let data=try! JSONSerialization.data(withJSONObject:trace,options:[.prettyPrinted,.sortedKeys])
                    if CommandLine.arguments.count>3 { try! data.write(to:URL(fileURLWithPath:CommandLine.arguments[3]+".failure.json")) }
                    print("FAIL:",message,"state:",model.state!,"phases:",phases,"latencies:",latencies);fflush(stdout);exit(1)
                }
            }
            tracker.configure(enabled:true,mirror:false,source:source)
            // Deliver on a capture queue, just like AVFoundation, independent
            // of main-thread rendering and observation callbacks.
            let captureLock=NSLock(), producer=DispatchSource.makeTimerSource(queue:DispatchQueue(label:"synthetic.camera"))
            var capturePose:String?=nil
            producer.schedule(deadline:.now(),repeating:1.0/30)
            producer.setEventHandler {
                captureLock.lock();let pose=capturePose;captureLock.unlock()
                guard let pose=pose else { return }
                let (buffer,data)=prepared[pose]!, time=ProcessInfo.processInfo.systemUptime*1000
                if kind=="pixel-buffer" { tracker.pixels(buffer,time:time,source:source) }
                else { tracker.jpeg(data,time:time,source:source) }
            }
            producer.resume()
            func send(_ pose:String,_ frames:Int) {
                let isDriveStage=["reachy-hold","lamp-hold","recovery-hold"].contains(stage)
                let seconds=isDriveStage ? (sustainedHold ?? Double(frames)*0.1) : Double(frames)*0.1
                if isDriveStage { print("RUN: \(kind) \(stage), \(seconds)s generated-hand hold");fflush(stdout) }
                captureLock.lock();capturePose=pose;captureLock.unlock()
                RunLoop.current.run(until:Date().addingTimeInterval(seconds))
                captureLock.lock();capturePose=nil;captureLock.unlock()
            }

            // Warm-up and deliberate release, followed by actual asynchronous inference.
            send("open",15);stage="reachy-hold";send("pinch",10)
            var heldCheckpoints=[model.state!.active]
            check(trace.contains { $0["active"] as? Bool == true } && model.state!.pose[0]>0.1,"\(kind): real-time Vision did not drive Reachy")
            stage="switch-held";model.selected="lamp";model.switchDevice();let stopped=model.state!.pose
            send("pinch",5)
            check(!model.state!.active && model.state!.pose==stopped,"\(kind): held switch moved Lamp")
            let lampBegin=trace.count
            stage="lamp-open";send("open",5);stage="lamp-hold";send("pinch",10);heldCheckpoints.append(model.state!.active)
            check(trace[lampBegin...].contains { $0["active"] as? Bool == true } && model.state!.pose[0]>0.1,"\(kind): fresh pinch did not drive Lamp")
            stage="release";send("open",3);let released=model.state!.pose
            RunLoop.current.run(until:Date().addingTimeInterval(0.35))
            check(!model.state!.active && model.state!.pose==released,"\(kind): release did not freeze")
            stage="stale-held";send("pinch",4);check(!model.state!.active,"\(kind): stale held input rearmed")
            let recoveryBegin=trace.count
            stage="recovery-open";send("open",3);stage="recovery-hold";send("pinch",6);heldCheckpoints.append(model.state!.active)
            check(trace[recoveryBegin...].contains { $0["active"] as? Bool == true },"\(kind): fresh recovery failed")
            stage="hand-lost";send("blank",3);check(!model.state!.active,"\(kind): lost hand still driving")
            producer.cancel();tracker.configure(enabled:false,mirror:false,source:UUID());model.timer?.invalidate()
            let sorted=latencies.sorted()
            let transitions=zip(trace,trace.dropFirst()).filter { a,b in a["active"] as? Bool == true && b["active"] as? Bool == false && b["phase"] as? String == "pinched" }
            // A required stop when selecting another embodiment is not a live
            // tracking failure. Preserve/count it separately from held dropouts.
            let expectedSwitchStops=transitions.filter { a,b in a["device"] as? String != b["device"] as? String && b["stage"] as? String == "switch-held" }.count
            let dropouts=transitions.count-expectedSwitchStops
            let continuous=heldCheckpoints.allSatisfy { $0 } && dropouts==0
            interrupted = interrupted || !continuous
            if CommandLine.arguments.count>3 {
                try JSONSerialization.data(withJSONObject:trace,options:[.prettyPrinted,.sortedKeys]).write(to:URL(fileURLWithPath:CommandLine.arguments[3]+"."+kind+".trace.json"))
            }
            let report:[String:Any]=["source":kind,"continuousHoldVerified":continuous,"heldCheckpointActive":heldCheckpoints,"interruptionsWhilePinched":dropouts,"expectedHeldSwitchStops":expectedSwitchStops,"input":"AI-generated hand images","clock":"real monotonic clock and production asynchronous tracker","syntheticCameraFps":30,"receivedObservations":received,"phases":phases,"medianDeliveryMs":sorted[sorted.count/2],"maxAcceptedDeliveryMs":sorted.last!,"reachyAndLamp":true,"switchWhilePinchedBlocked":true,"releaseAndStaleStopped":true,"noHandStopped":true,"physicalOutput":model.state!.hardware]
            var timedReport=report
            timedReport["requestedSustainedHoldSeconds"]=sustainedHold as Any? ?? NSNull()
            timedReport["testScope"]="Synthetic image streaming through production tracker and simulation; no physical cameras or motors"
            reports.append(timedReport);print(String(data:try JSONSerialization.data(withJSONObject:timedReport,options:.sortedKeys),encoding:.utf8)!);fflush(stdout)
        }
        if CommandLine.arguments.count>3 { try JSONSerialization.data(withJSONObject:reports,options:[.prettyPrinted,.sortedKeys]).write(to:URL(fileURLWithPath:CommandLine.arguments[3])) }
        print("PASS: functional movement, switching and stop checks through production asynchronous camera paths; inspect continuousHoldVerified separately")
        if interrupted { print("DEGRADED: live timing interrupted held gestures; continuous operation is not verified. Watchdog unchanged.");exit(2) }
    }
}
