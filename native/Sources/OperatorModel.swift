#if os(macOS)
import AppKit
#else
import UIKit
#endif
import Combine
import JavaScriptCore

final class OperatorModel: ObservableObject {
    static var applicationActive:Bool {
        #if os(macOS)
        return NSApplication.shared.isActive
        #else
        return UIApplication.shared.applicationState == .active
        #endif
    }
    static var inactiveNotification:Notification.Name {
        #if os(macOS)
        return NSApplication.didResignActiveNotification
        #else
        return UIApplication.willResignActiveNotification
        #endif
    }
    // Tracked spatial/depth targets use the same receiver clock and clutch gate.
    func acceptTarget(time:Double,target:[Double],targetId:String,held:Bool,source:String) {
        guard handControl, connected, isActive(), time>invalidBefore else { return }
        let now=clock()
        guard now-time<=200 else { stop("target stale");return }
        context.objectForKeyedSubscript("trackedInput").call(withArguments:[time,now,held,target,targetId,handAction,source])
        tick()
    }
    let context = JSContext()!
    let simulation:Simulation
    private let clock:()->Double
    private let isActive:()->Bool
    @Published var state: Snapshot?
    @Published var selected = "reachy"
    var manualAction:String?
    var manualSource:String {
        #if os(macOS)
        return "native_mac_clutch"
        #else
        return "native_touch_clutch"
        #endif
    }
    @Published var lastInterruption = "None"
    @Published var held = false
    @Published var connected = true
    @Published var handControl = true
    @Published var handAction = "acknowledge"
    @Published var gestureStatus = "Open hand, then pinch to aim"
    private var gestureArmed=false
    private var invalidBefore=0.0
    var timer: Timer?
    init(resourceDirectory:URL? = nil, autoTick:Bool = true, clock:@escaping ()->Double = { ProcessInfo.processInfo.systemUptime*1000 }, isActive:@escaping ()->Bool = { OperatorModel.applicationActive }) {
        self.clock=clock; self.isActive=isActive
        simulation=Simulation(resourceDirectory:resourceDirectory)
        context.exceptionHandler = { _, e in print("Intent core error: \(e?.toString() ?? "unknown")") }
        let url=(resourceDirectory ?? Bundle.main.resourceURL)!.appendingPathComponent("intent-core.js")
        context.evaluateScript(try! String(contentsOf:url,encoding:.utf8))
        tick()
        if autoTick { timer=Timer.scheduledTimer(withTimeInterval:1/30,repeats:true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer!,forMode:.common) }
        NotificationCenter.default.addObserver(forName:OperatorModel.inactiveNotification,object:nil,queue:.main) { [weak self] _ in self?.stop("focus lost") }
    }
    func stop(_ reason:String = "released") {
        held=false; gestureArmed=false; invalidBefore=clock()
        gestureStatus="Open hand before pinching · \(reason)"
        context.objectForKeyedSubscript("stopDrive").call(withArguments:[reason]); tick()
    }
    func choose(_ target:String) { stop(); context.objectForKeyedSubscript("chooseTarget").call(withArguments:[target]); tick() }
    func switchDevice() { stop(); context.objectForKeyedSubscript("chooseDevice").call(withArguments:[selected]); tick() }
    func tick() {
        let ms=clock()
        let result=handControl ? context.objectForKeyedSubscript("handTick").call(withArguments:[ms]) : context.objectForKeyedSubscript("step").call(withArguments:[ms,held,connected,manualAction ?? "",manualSource])
        if let text=result?.toString(), let data=text.data(using:.utf8), let s=try? JSONDecoder().decode(Snapshot.self,from:data) {
            if held && !s.active && s.reason != "release to arm" && lastInterruption != s.reason {lastInterruption=s.reason}
            // Keep the watchdog ticking, but do not invalidate the whole SwiftUI
            // screen and SceneKit graph at 30 Hz while nothing has changed.
            if state != s {state=s; simulation.apply(s)}
            if handControl && !s.ready && gestureArmed {
                gestureArmed=false; gestureStatus="Tracking paused · show an open hand to re-arm"
            }
        }
    }
    func acceptHand(_ observation:HandObservation) {
        guard handControl else { return }
        let now=clock()
        guard isActive(), connected else { return }
        guard observation.time>invalidBefore else { return }
        guard now-observation.time<=200, observation.phase != "lost" else { stop("tracking lost or stale"); return }
        if observation.phase == "open" { gestureArmed=true }
        guard gestureArmed else { gestureStatus="Open your hand before pinching"; return }
        // A confident closing hand may take longer than 200 ms. While armed by
        // a real open hand, fresh non-pinched observations keep the release state
        // alive; only the debounced pinch engages. Timer ticks never do this.
        context.objectForKeyedSubscript("handInput").call(withArguments:[observation.time,now,observation.phase=="pinched",observation.target,handAction,observation.source])
        tick()
        gestureStatus=state?.ready != true ? "Open your hand before pinching" : state?.active == true ? "PINCH DRIVING · release to stop" : observation.phase == "open" ? "Ready · pinch and move your hand" : observation.message
    }
}
