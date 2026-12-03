import Foundation
import Vision
import ImageIO

@main struct FixtureTests {
    static func main() throws {
        let frames=try FixtureFrames(folder:URL(fileURLWithPath:CommandLine.arguments[1]))
        var rows=[[String:Any]](), failures=0
        for pose in ["open","pinch","blank"] {
            for (name,u,scale,mirror) in [("center",0.5,0.65,false),("left",0.25,0.65,false),("right-limit",0.94,0.5,false),("small",0.5,0.4,false),("mirrored",0.5,0.65,true)] {
                if pose=="blank" && name != "center" { continue }
                let image=frames.frame(pose:pose,u:u,scale:scale,mirror:mirror)
                var filter=HandGesture(), observation=HandObservation.lost(0,"")
                var latency=0.0
                for i in 0..<3 {
                    let start=ProcessInfo.processInfo.systemUptime
                    observation=HandVision.observe(VNImageRequestHandler(cgImage:image,orientation:.up,options:[:]),time:1000+Double(i)*100,aspect:4/3,mirror:false,gesture:&filter)
                    latency=(ProcessInfo.processInfo.systemUptime-start)*1000
                }
                let expected=pose=="pinch" ? "pinched" : pose=="open" ? "open" : "lost"
                let ok=observation.phase==expected
                if !ok { failures += 1 }
                let row:[String:Any] = ["input":"AI-generated synthetic hand image","pose":pose,"variant":name,"phase":observation.phase,"expected":expected,"passed":ok,"message":observation.message,"target":observation.target,"lastInferenceMs":latency]
                rows.append(row);print(String(data:try JSONSerialization.data(withJSONObject:row,options:.sortedKeys),encoding:.utf8)!);fflush(stdout)
            }
        }
        if CommandLine.arguments.count>2 { try JSONSerialization.data(withJSONObject:rows,options:[.prettyPrinted,.sortedKeys]).write(to:URL(fileURLWithPath:CommandLine.arguments[2])) }
        print("Synthetic image Vision tests: \(rows.count-failures)/\(rows.count) passed. No real webcam/hardware validation claimed.")
        exit(failures==0 ? 0 : 1)
    }
}
