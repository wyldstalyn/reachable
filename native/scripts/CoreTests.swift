import Foundation
import JavaScriptCore
let source=try String(contentsOfFile:CommandLine.arguments[1],encoding:.utf8)
let js=JSContext()!
js.exceptionHandler={ _,e in fatalError(e?.toString() ?? "JS exception") }
js.evaluateScript(source)
func step(_ t:Double,_ held:Bool,_ connected:Bool=true)->[String:Any] {
    let s=js.objectForKeyedSubscript("step").call(withArguments:[t,held,connected])!.toString()!
    return try! JSONSerialization.jsonObject(with:Data(s.utf8)) as! [String:Any]
}
func pose(_ s:[String:Any])->[Double] { s["pose"] as! [Double] }
func active(_ s:[String:Any])->Bool { s["active"] as! Bool }
assert(!active(step(0,false)))
assert(active(step(20,true)))
let moving=step(40,true)
let stopped=step(60,false)
assert(pose(moving)==pose(stopped))
assert(pose(step(80,false))==pose(stopped))
_ = step(100,true)
let last=step(120,true)
assert(!active(step(340,true,false)))
assert(pose(step(360,true))==pose(last))
_ = step(380,false)
assert(active(step(400,true)))
js.objectForKeyedSubscript("chooseTarget").call(withArguments:["exhibit"])
_ = step(420,false); _ = step(440,true)
js.objectForKeyedSubscript("chooseDevice").call(withArguments:["lamp"])
let switched=step(460,true)
assert(!active(switched))
assert((switched["intent"] as! [String:Any])["targetId"] as! String == "exhibit-02")
_ = step(480,false)
assert(active(step(500,true)))
js.objectForKeyedSubscript("chooseTarget").call(withArguments:["edge"])
_ = step(520,false)
var end=[String:Any]()
for t in stride(from:540.0,through:1800,by:20) { end=step(t,true) }
assert((end["aim"] as! [String:Any])["status"] as! String == "unreachable")
assert(pose(end)[0] <= 0.523599)
assert(end["hardware"] as! Bool == false)
print("PASS: JavaScriptCore native bridge, release, stale input, switch with pending intent, fresh clutch, target identity, lamp bounds, hardware disabled")
js.evaluateScript("controller = new IntentController(); sequence=0;")
var handTrace=[[String:Any]]()
func hand(_ t:Double,_ held:Bool,_ target:[Double]=[0.7,0.05,1]) {
    js.objectForKeyedSubscript("handInput").call(withArguments:[t,t,held,target,"acknowledge"])
    handTrace.append(["fixture":"synthetic camera-hand adapter test","event":"observation","time":t,"held":held,"target":target])
}
func handTick(_ t:Double)->[String:Any] {
    let s=js.objectForKeyedSubscript("handTick").call(withArguments:[t])!.toString()!
    let state=try! JSONSerialization.jsonObject(with:Data(s.utf8)) as! [String:Any]
    handTrace.append(["fixture":"synthetic camera-hand adapter test","event":"tick","time":t,"state":state])
    return state
}
_ = handTick(0); hand(10,true); assert(!active(handTick(10)))
hand(20,false); hand(40,true); assert(active(handTick(40)))
assert((handTick(60)["intent"] as! [String:Any])["targetId"] as! String == "camera-aim-01")
js.objectForKeyedSubscript("chooseDevice").call(withArguments:["lamp"])
hand(80,true); assert(!active(handTick(80)))
hand(100,false)
for t in stride(from:120.0,through:1600,by:20) { hand(t,true); _=handTick(t) }
let limited=handTick(1620)
assert((limited["aim"] as! [String:Any])["status"] as! String == "unreachable")
assert(pose(limited)[0] <= 0.523599 && limited["hardware"] as! Bool == false)
hand(1640,false); let frozen=pose(handTick(1640)); assert(pose(handTick(1680))==frozen)
hand(1700,true); _=handTick(1700)
// Timer ticks alone must not refresh the last actual camera observation.
for t in stride(from:1720.0,through:1940,by:20) { _=handTick(t) }
assert(!active(handTick(1940)))
hand(1960,true); assert(!active(handTick(1960)))
print("PASS: camera hand bridge — no implicit clutch, stable target identity, switch while pinched, bounded lamp aim, release, no synthetic heartbeats, stale input and no physical output")
if CommandLine.arguments.count>2 {
    let lines=try handTrace.map { String(data:try JSONSerialization.data(withJSONObject:$0,options:[.sortedKeys]),encoding:.utf8)! }.joined(separator:"\n")+"\n"
    try lines.write(toFile:CommandLine.arguments[2],atomically:true,encoding:.utf8)
    print("Wrote \(handTrace.count) synthetic hand command trace rows; no camera data")
}
