import Foundation

struct HandPoint: Equatable { var x:Double; var y:Double; var confidence:Double = 1 }
struct HandObservation: Equatable {
    var time:Double
    var phase:String
    var message:String
    var thumb:HandPoint?
    var index:HandPoint?
    var target:[Double] = [0,0,1]
    var aspect:Double = 16/9
    var source:String = "native_camera_hand"
    static func lost(_ time:Double,_ message:String)->Self { Self(time:time,phase:"lost",message:message) }
}

// Pure gesture policy, shared by local pixels and robot JPEGs. No camera/motor APIs.
struct HandGesture {
    private var pinched=false
    private var closeSince:Double?
    private var lastTime:Double?
    mutating func reset() { pinched=false; closeSince=nil; lastTime=nil }
    mutating func update(time:Double,points:[HandPoint],aspect:Double,mirror:Bool)->HandObservation {
        guard time.isFinite, aspect.isFinite, aspect>0, points.count==5,
              points.allSatisfy({ $0.confidence>=0.5 && $0.x.isFinite && $0.y.isFinite && (0...1).contains($0.x) && (0...1).contains($0.y) }) else {
            reset(); return .lost(time,"Hand uncertain · show one whole hand")
        }
        if let previous=lastTime, time<=previous || time-previous>200 { reset() }
        lastTime=time
        func distance(_ a:HandPoint,_ b:HandPoint)->Double { hypot((a.x-b.x)*aspect,a.y-b.y) }
        // thumb tip, index tip, wrist, index knuckle, little-finger knuckle.
        let scale=max(distance(points[2],points[3]),distance(points[3],points[4]))
        guard scale>0.045 else { reset(); return .lost(time,"Hand too small · move closer") }
        let ratio=distance(points[0],points[1])/scale
        var phase="uncertain"
        if ratio>=0.55 { pinched=false; closeSince=nil; phase="open" }
        else if pinched { phase="pinched" }
        else if ratio<=0.35 {
            if closeSince == nil { closeSince=time }
            if time-closeSince!>=80 { pinched=true; phase="pinched" } else { phase="closing" }
        } else { closeSince=nil }
        func view(_ p:HandPoint)->HandPoint { HandPoint(x:mirror ? 1-p.x : p.x,y:p.y,confidence:p.confidence) }
        let thumb=view(points[0]), index=view(points[1])
        let x=(thumb.x+index.x)/2, y=(thumb.y+index.y)/2
        let target=[(x-0.5)*1.4,(y-0.5)*0.6,1.0]
        return HandObservation(time:time,phase:phase,message:phase=="pinched" ? "PINCH · aim simulation" : phase=="open" ? "Hand open · ready to pinch" : "Bring thumb and index together",thumb:thumb,index:index,target:target,aspect:aspect)
    }
}
