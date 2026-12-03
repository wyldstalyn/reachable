#if os(macOS)
import AppKit
typealias SceneScalar = CGFloat
#else
import UIKit
typealias NSColor = UIColor
typealias SceneScalar = Float
#endif
import SceneKit
import simd

struct Intent: Decodable, Equatable { var targetId: String; var target: [Double]; var action: String }
struct Angles: Decodable, Equatable { var yaw: Double; var tilt: Double }
struct Aim: Decodable, Equatable { var requested: Angles; var observed: Angles; var errorRad: Double; var reachable: Bool; var status: String }
struct Snapshot: Decodable, Equatable { var device: String; var active: Bool; var ready: Bool; var reason: String; var pose: [Double]; var intent: Intent; var aim: Aim; var ignored: [String]; var hardware: Bool }
struct Joint: Decodable { var name: String; var parent: String; var child: String; var xyz: [Float]; var rpy: [Float]; var axis: [Float] }

final class Simulation {
    let scene = SCNScene(), reachy = SCNNode(), lamp = SCNNode(), body = SCNNode(), head = SCNNode()
    var antennas = [SCNNode](), lampJoints = [(SCNNode, SIMD3<Float>)](), markers = [SCNNode]()
    let camera = SCNNode(), reachyFPV = SCNNode(), lampAimView = SCNNode()
    private var device="reachy"
    var fpvCamera:SCNNode { device == "reachy" ? reachyFPV : lampAimView }
    let handTarget=SCNNode()
    func mesh(_ geometry: SCNGeometry, _ color: NSColor, _ parent: SCNNode, _ p: SCNVector3 = SCNVector3Zero) -> SCNNode {
        geometry.firstMaterial?.diffuse.contents = color
        let n = SCNNode(geometry: geometry); n.position = p; parent.addChildNode(n); return n
    }
    init(resourceDirectory:URL? = nil) {
        scene.background.contents = NSColor(red:0.07,green:0.12,blue:0.15,alpha:1)
        camera.camera = SCNCamera(); camera.camera?.fieldOfView = 35
        camera.position = SCNVector3(0,1.0,1.9); camera.look(at:SCNVector3(0,0.18,0.3)); scene.rootNode.addChildNode(camera)
        let light = SCNNode(); light.light = SCNLight(); light.light?.type = .omni; light.light?.intensity = 1400; light.position = SCNVector3(1,3,2); scene.rootNode.addChildNode(light)
        let ambient = SCNNode(); ambient.light = SCNLight(); ambient.light?.type = .ambient; ambient.light?.intensity = 650; scene.rootNode.addChildNode(ambient)
        _ = mesh(SCNBox(width:1.5,height:0.035,length:1.4,chamferRadius:0.01),.darkGray,scene.rootNode,SCNVector3(0,-0.02,0))
        scene.rootNode.addChildNode(reachy); scene.rootNode.addChildNode(lamp)
        // Dimensions and named joints ported from existing Oblique createReachyMiniPreview.
        _ = mesh(SCNCylinder(radius:0.08,height:0.038),.white,reachy,SCNVector3(0,0.019,0))
        body.position.y = 0.095; reachy.addChildNode(body)
        _ = mesh(SCNCylinder(radius:0.076,height:0.082),.white,body,SCNVector3(0,-0.015,0))
        _ = mesh(SCNCylinder(radius:0.023,height:0.03),.gray,body,SCNVector3(0,0.036,0))
        head.position.y = 0.078; body.addChildNode(head)
        _ = mesh(SCNBox(width:0.18,height:0.064,length:0.074,chamferRadius:0.017),.white,head)
        // SceneKit cameras look along local -Z; the proxy's eyes face +Z.
        // Mount just in front of the face and inherit actual commanded head pose.
        for view in [reachyFPV,lampAimView] {
            view.camera=SCNCamera();view.camera?.fieldOfView=65
            view.camera?.zNear=0.005;view.camera?.zFar=20
        }
        reachyFPV.position=SCNVector3(0,0,0.064)
        reachyFPV.eulerAngles.y = .pi;head.addChildNode(reachyFPV)
        // Lamp optics/extrinsics are unknown. This is a separate semantic aim
        // preview at the intent origin, never a claimed lamp camera mounting.
        lampAimView.position=SCNVector3(0,0.173,0.056)
        scene.rootNode.addChildNode(lampAimView)
        for x in [-0.043,0.043] {
            let eye = mesh(SCNSphere(radius:0.0275),.black,head,SCNVector3(x,0.001,0.049)); eye.scale.z = 0.32
            _ = mesh(SCNSphere(radius:0.0024),.white,head,SCNVector3(x-0.007,0.010,0.060))
        }
        for sign: Float in [-1,1] {
            let a = SCNNode(); a.position = SCNVector3(sign * 0.062,0.035,-0.006); head.addChildNode(a); antennas.append(a)
            _ = mesh(SCNCylinder(radius:0.0018,height:0.083),.black,a,SCNVector3(0,0.043,0))
        }
        _ = mesh(SCNCylinder(radius:0.09,height:0.035),.systemOrange,lamp,SCNVector3(0,0.015,0))
        let frame = SCNNode(); frame.eulerAngles.x = -.pi/2; lamp.addChildNode(frame)
        var links = ["base":frame]
        if let u=(resourceDirectory ?? Bundle.main.resourceURL)?.appendingPathComponent("lamp-kinematics.json"), let data=try? Data(contentsOf:u), let joints=try? JSONDecoder().decode([Joint].self,from:data) {
            for j in joints {
                let origin=SCNNode(); origin.position=SCNVector3(j.xyz[0],j.xyz[1],j.xyz[2])
                origin.simdOrientation=simd_quatf(angle:j.rpy[2],axis:SIMD3(0,0,1))*simd_quatf(angle:j.rpy[1],axis:SIMD3(0,1,0))*simd_quatf(angle:j.rpy[0],axis:SIMD3(1,0,0))
                let parent=links[j.parent]!; parent.addChildNode(origin)
                let length=simd_length(SIMD3<Float>(j.xyz)); if length > 0 {
                    let bone=mesh(SCNCylinder(radius:0.008,height:CGFloat(length)),.systemOrange,parent)
                    bone.simdPosition=SIMD3<Float>(j.xyz)/2; bone.simdOrientation=simd_quatf(from:SIMD3(0,1,0),to:simd_normalize(SIMD3<Float>(j.xyz)))
                }
                let joint=SCNNode(); origin.addChildNode(joint); links[j.child]=joint
                lampJoints.append((joint,simd_normalize(SIMD3<Float>(j.axis))))
                _ = mesh(SCNSphere(radius:0.013),.white,joint)
            }
            if let end=links["head"] { let n=mesh(SCNSphere(radius:0.055),.systemOrange,end); n.scale.y = 0.6 }
        }
        for p in [[-0.28,0.1,1.0],[0.45,0.12,1.0],[0.7,0.05,1.0]] {
            markers.append(mesh(SCNSphere(radius:0.018),.gray,scene.rootNode,SCNVector3(p[0]*0.6,0.173+p[1]*0.6,0.056+p[2]*0.6)))
        }
        for (i, label) in ["Visitor", "Exhibit", "Limit test"].enumerated() {
            let text=SCNText(string:label,extrusionDepth:0)
            text.font = .systemFont(ofSize:10,weight:.semibold); text.firstMaterial?.diffuse.contents=NSColor.white
            let node=SCNNode(geometry:text); node.scale=SCNVector3(0.003,0.003,0.003)
            node.position=SCNVector3(-0.045,0.025,0); node.constraints=[SCNBillboardConstraint()]
            markers[i].addChildNode(node)
        }
        handTarget.geometry=SCNSphere(radius:0.025); handTarget.geometry?.firstMaterial?.diffuse.contents=NSColor.systemGreen
        scene.rootNode.addChildNode(handTarget); handTarget.isHidden=true
    }
    func apply(_ s: Snapshot) {
        SCNTransaction.begin(); SCNTransaction.disableActions = true
        device=s.device
        if device == "lamp" {
            let yaw=s.aim.observed.yaw, tilt=s.aim.observed.tilt
            let origin=lampAimView.position
            lampAimView.look(at:SCNVector3(Double(origin.x)+sin(yaw)*cos(tilt),Double(origin.y)+sin(tilt),Double(origin.z)+cos(yaw)*cos(tilt)))
        }
        reachy.isHidden = s.device != "reachy"; lamp.isHidden = s.device != "lamp"
        if s.device == "reachy" { body.eulerAngles.y=SceneScalar(s.pose[0]); head.eulerAngles.x=SceneScalar(s.pose[1]); antennas[0].eulerAngles.z = -SceneScalar(s.pose[2]); antennas[1].eulerAngles.z = -SceneScalar(s.pose[3]) }
        else { for (i,j) in lampJoints.enumerated() { j.0.simdOrientation=simd_quatf(angle:Float(s.pose[i]),axis:j.1) } }
        handTarget.isHidden = !["camera-aim-01","depth-target-01"].contains(s.intent.targetId)
        if !handTarget.isHidden { handTarget.position=SCNVector3(s.intent.target[0]*0.6,0.173+s.intent.target[1]*0.6,0.056+s.intent.target[2]*0.6); handTarget.geometry?.firstMaterial?.diffuse.contents=s.aim.reachable ? NSColor.systemGreen : NSColor.systemOrange }
        for (i,n) in markers.enumerated() { n.isHidden = !handTarget.isHidden || (i == 2 && s.intent.targetId != "exhibit-edge-03"); n.geometry?.firstMaterial?.diffuse.contents = ["visitor-01","exhibit-02","exhibit-edge-03"][i] == s.intent.targetId ? NSColor.systemGreen : NSColor.gray }
        SCNTransaction.commit()
    }
}
