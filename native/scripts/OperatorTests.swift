import Foundation
import AppKit
import Combine

@main struct OperatorTests {
    static func main() throws {
        let resources=URL(fileURLWithPath:CommandLine.arguments[1])
        var now=1000.0, focused=true
        let model=OperatorModel(resourceDirectory:resources,autoTick:false,clock:{now},isActive:{focused})
        var filter=HandGesture(), checks=0
        func check(_ ok:Bool,_ message:String) { precondition(ok,message); checks += 1 }
        func advance(_ ms:Double) { let end=now+ms; while now<end { now=min(end,now+20); model.tick() } }
        func points(_ gap:Double,_ x:Double=0.5,_ y:Double=0.65)->[HandPoint] {
            [HandPoint(x:x-gap/2,y:y),HandPoint(x:x+gap/2,y:y),HandPoint(x:x,y:y-0.3),HandPoint(x:x,y:y-0.1),HandPoint(x:x-0.1,y:y-0.15)]
        }
        func sample(_ gap:Double,_ x:Double=0.5,_ y:Double=0.65) {
            advance(70); let hand=filter.update(time:now,points:points(gap,x,y),aspect:1,mirror:false)
            model.acceptHand(hand)
        }
        func pinch(_ x:Double=0.5) { sample(0.01,x);sample(0.01,x);sample(0.01,x) }
        var publications=0
        let subscription=model.$state.sink { _ in publications += 1 }
        advance(100);check(publications==1,"Idle timer must preserve watchdog without republishing identical view state")
        subscription.cancel()
        pinch(); check(!model.state!.active,"An initial held pinch must not arm")
        sample(0.2)
        // Move slowly through the hysteresis band without losing a valid release.
        for _ in 0..<12 { sample(0.09); check(!model.state!.active,"Closing is not engaged") }
        pinch(0.7); check(model.state!.active,"Slow deliberate pinch must engage after an open hand")
        for _ in 0..<8 { sample(0.01,0.7) }
        check(model.state!.pose[0]>0.1,"Pinch position must actually turn Reachy")
        sample(0.2,0.7); let released=model.state!.pose
        advance(300);check(model.state!.pose==released && !model.state!.active,"Release must freeze unfinished commands")
        sample(0.2,0.7);pinch(0.7)
        let target=model.state!.intent.target
        model.selected="lamp";model.switchDevice()
        check(model.state!.intent.target==target && model.state!.intent.targetId=="camera-aim-01","Switch must preserve target identity")
        let lampStart=model.state!.pose
        for _ in 0..<8 { sample(0.01,0.7) }
        check(!model.state!.active && model.state!.pose==lampStart,"Held pinch across switch must not move lamp")
        sample(0.2,0.7);pinch(0.7)
        check(model.state!.active,"Lamp requires and accepts a fresh pinch")
        for _ in 0..<30 { sample(0.01,0.95) }
        check(model.state!.aim.status=="unreachable" && model.state!.pose[0]<=0.523599,"Lamp limit must remain unreachable")
        check(model.state!.ignored.contains(where:{$0.contains("unsupported")}),"Lamp acknowledgement must remain explicitly unsupported")
        advance(300);let stalePose=model.state!.pose
        check(!model.state!.active,"Absent frames must stop motion")
        for _ in 0..<5 { sample(0.01,0.7) }
        check(!model.state!.active && model.state!.pose==stalePose,"Held tracking after stale input must not rearm")
        sample(0.2);pinch();check(model.state!.active,"Release rearms after stale input")
        // A fresh frame can arrive after the previous command expired, before
        // the render timer runs. receive() then reports generic release-to-arm.
        advance(150)
        let delayed=HandObservation(time:now,phase:"pinched",message:"pinch",target:[0.3,0.1,1])
        now += 65
        model.acceptHand(delayed)
        check(!model.state!.active && !model.state!.ready,"Receiver expiry must stop even with a fresh current frame")
        advance(70);model.acceptHand(HandObservation(time:now,phase:"closing",message:"closing"))
        advance(90);model.acceptHand(HandObservation(time:now,phase:"pinched",message:"pinch"))
        check(!model.state!.active,"Closing after receiver expiry cannot replace an explicit open hand")
        sample(0.2);pinch();check(model.state!.active,"Explicit open hand recovers receiver expiry")
        model.stop("camera changed");let cameraStop=model.state!.pose
        for _ in 0..<5 { sample(0.01) }
        check(model.state!.pose==cameraStop && !model.state!.active,"Camera change must require open hand")
        sample(0.2);pinch();focused=false
        model.stop("focus lost");let unfocused=model.state!.pose
        sample(0.2);pinch(0.7)
        check(model.state!.pose==unfocused && !model.state!.active,"Background hand input must not arm")
        focused=true;pinch();check(!model.state!.active,"Refocus while pinched must not arm")
        sample(0.2);pinch();check(model.state!.active,"Fresh open hand after focus recovery must work")
        advance(70);model.acceptHand(.lost(now,"two hands"));let lost=model.state!.pose
        pinch();check(!model.state!.active && model.state!.pose==lost,"Ambiguous hand must force a new release")
        sample(0.2);pinch();model.connected=false;advance(350)
        check(!model.state!.active,"Cut input must expire")
        model.connected=true;model.stop("input restored");pinch()
        check(!model.state!.active,"Restoring input while pinched must not rearm")
        check(model.state!.hardware==false,"Physical output must remain disabled")
        print("PASS: \(checks) checks through the actual native OperatorModel, HandGesture, JavaScriptCore and simulation scene; simulated clock, no camera or hardware")
    }
}
