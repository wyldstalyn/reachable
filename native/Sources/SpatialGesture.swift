import Foundation
import simd

// Real 3D pinch distances; targets remain a labeled virtual operator plane.
struct SpatialGesture {
    private var pinched=false
    private var closingSince:Double?
    private var lastTime:Double?
    mutating func reset() {pinched=false;closingSince=nil;lastTime=nil}
    mutating func update(time:Double,points:[SIMD3<Float>])->HandObservation {
        guard points.count==5,time.isFinite,points.allSatisfy({$0.x.isFinite && $0.y.isFinite && $0.z.isFinite}) else {reset();return .lost(time,"Spatial hand uncertain")}
        if let previous=lastTime,time<=previous || time-previous>200 {reset()}
        lastTime=time
        let scale=max(simd_distance(points[2],points[3]),simd_distance(points[3],points[4]))
        guard scale>0.02 else {reset();return .lost(time,"Spatial palm uncertain")}
        let ratio=simd_distance(points[0],points[1])/scale
        var phase="closing"
        if ratio>=0.55 {pinched=false;closingSince=nil;phase="open"}
        else if pinched {phase="pinched"}
        else if ratio<=0.35 {if closingSince==nil {closingSince=time};if time-closingSince!>=80 {pinched=true;phase="pinched"}}
        else {closingSince=nil}
        let p=(points[0]+points[1])/2
        guard p.z < -0.08 && p.z > -1.5 else {reset();return .lost(time,"Keep the right hand in front of you")}
        return HandObservation(time:time,phase:phase,message:phase=="pinched" ? "Spatial pinch driving" : "Open right hand, then pinch",target:[Double(p.x)*2,Double(p.y+0.25)*2,1],source:"vision_hand_tracking")
    }
}
