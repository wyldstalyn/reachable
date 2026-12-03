import AppKit
import SceneKit
import JavaScriptCore
import Metal
import simd

@main struct FPVTests {
    static func main() throws {
        let resources=URL(fileURLWithPath:CommandLine.arguments[1]), out=URL(fileURLWithPath:CommandLine.arguments[2])
        try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)
        var now=1000.0, checks=0
        let model=OperatorModel(resourceDirectory:resources,autoTick:false,clock:{now},isActive:{true})
        model.handControl=false
        func check(_ ok:Bool,_ label:String) { precondition(ok,label);checks += 1 }
        func drive() { model.held=false;now += 20;model.tick();model.held=true;for _ in 0..<80 { now += 20;model.tick() };model.held=false;now += 20;model.tick() }
        func forward(_ n:SCNNode)->SIMD3<Float> { let c=n.simdWorldTransform.columns.2;return -SIMD3(c.x,c.y,c.z) }
        func target()->SCNVector3 { let p=model.state!.intent.target;return SCNVector3(p[0]*0.6,0.173+p[1]*0.6,0.056+p[2]*0.6) }
        func capture(_ name:String,_ title:String) throws {
            let renderer=SCNRenderer(device:MTLCreateSystemDefaultDevice(),options:nil);renderer.scene=model.simulation.scene
            let image=NSImage(size:NSSize(width:1200,height:470));image.lockFocus()
            NSColor(calibratedRed:0.035,green:0.065,blue:0.09,alpha:1).setFill();NSRect(x:0,y:0,width:1200,height:470).fill()
            func text(_ s:String,_ x:Double,_ y:Double,_ size:Double) { (s as NSString).draw(at:NSPoint(x:x,y:y),withAttributes:[.font:NSFont.systemFont(ofSize:size,weight:.semibold),.foregroundColor:NSColor.white]) }
            text(title,20,430,24);text("OUTSIDE VIEW",20,395,14);text(model.selected=="reachy" ? "ROBOT FPV · SIMULATED" : "LAMP AIM VIEW · VIRTUAL, UNCALIBRATED",620,395,14)
            renderer.pointOfView=model.simulation.camera;renderer.snapshot(atTime:now/1000,with:CGSize(width:560,height:320),antialiasingMode:.multisampling4X).draw(in:NSRect(x:20,y:60,width:560,height:320))
            renderer.pointOfView=model.simulation.fpvCamera;renderer.snapshot(atTime:now/1000,with:CGSize(width:560,height:320),antialiasingMode:.multisampling4X).draw(in:NSRect(x:620,y:60,width:560,height:320))
            NSColor.white.setStroke();let cross=NSBezierPath();cross.lineWidth=1;cross.move(to:NSPoint(x:890,y:220));cross.line(to:NSPoint(x:910,y:220));cross.move(to:NSPoint(x:900,y:210));cross.line(to:NSPoint(x:900,y:230));cross.stroke()
            text("Synthetic scene · commanded pose · physical movement off",20,24,15)
            image.unlockFocus()
            let bitmap=NSBitmapImageRep(data:image.tiffRepresentation!)!
            try bitmap.representation(using:.png,properties:[:])!.write(to:out.appendingPathComponent(name+".png"))
        }
        let sim=model.simulation, outside=sim.camera.simdTransform
        check(sim.fpvCamera === sim.reachyFPV && sim.reachyFPV.parent === sim.head,"Reachy FPV must be physically mounted to proxy head")
        model.choose("exhibit")
        check(sim.reachyFPV.convertPosition(target(),from:nil).z<0,"Forward target must be in front of the camera's -Z axis")
        try capture("reachy-before","Reachy: target selected, head still neutral")
        drive()
        let expected=simd_act(sim.head.simdWorldOrientation,SIMD3<Float>(0,0,1))
        check(simd_dot(forward(sim.reachyFPV),expected)>0.9999,"FPV must follow actual head rotation")
        let local=sim.reachyFPV.convertPosition(target(),from:nil)
        print("Aligned FPV target local position:",local);fflush(stdout)
        check(atan2(hypot(Double(local.x),Double(local.y)),-Double(local.z))<0.06 && local.z<0,"Aligned target should approach crosshair within proxy mounting parallax")
        let stopped=sim.reachyFPV.simdWorldTransform
        now += 300;model.tick()
        check(sim.reachyFPV.simdWorldTransform==stopped,"Release/stale state must freeze FPV with head")
        try capture("reachy-after","Reachy: head aimed; target approaches the crosshair")
        model.selected="lamp";model.switchDevice()
        check(sim.fpvCamera === sim.lampAimView && !model.state!.active,"Switch selects virtual lamp view without movement")
        model.choose("edge");drive()
        let direction=forward(sim.lampAimView), yaw=atan2(Double(direction.x),Double(direction.z))
        check(abs(yaw-model.state!.aim.observed.yaw)<0.0001,"Lamp view must follow commanded aim, not requested aim")
        check(model.state!.aim.status=="unreachable" && abs(yaw)<=0.5236,"Lamp FPV must respect simulation limits")
        check(abs(sim.lampAimView.convertPosition(target(),from:nil).x)>0.03,"Unreachable target must remain off-center")
        try capture("lamp-limit","Lamp: unreachable target stays off-center at its aim limit")
        check(sim.camera.simdTransform==outside,"FPV must not change the outside camera")
        check(!model.state!.hardware,"No physical output")
        print("PASS: \(checks) FPV checks; head-mounted direction, forward target, alignment, frozen pose, switch, lamp limits, no hardware")
    }
}
