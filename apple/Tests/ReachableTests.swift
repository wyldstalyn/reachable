import XCTest
import UIKit
import AVFoundation
import simd
#if os(visionOS)
@testable import ReachableVision
#else
@testable import ReachablePhone
#endif

final class ReachableTests:XCTestCase {
    @MainActor func testRobotVideoLocalEndpointBoundary() {
        for valid in ["http://reachable.local:8766", "http://192.168.1.5:8766", "http://localhost:8766"] {XCTAssertNotNil(RobotVideo.endpoint(valid))}
        for invalid in ["https://example.com", "http://8.8.8.8", "http://user:secret@mac.local", "http://mac.local?token=secret", "http://mac.local/other"] {XCTAssertNil(RobotVideo.endpoint(invalid))}
    }
    func testRobotFrameDecodesImageAndRejectsStaleReplayAndMotorClaims() {
        let data=UIGraphicsImageRenderer(size:CGSize(width:8,height:8)).jpegData(withCompressionQuality:0.5) { c in UIColor.blue.setFill();c.fill(CGRect(x:0,y:0,width:8,height:8)) }.base64EncodedString()
        func frame(_ sequence:Int=1,_ age:Double=0,_ motors:Bool=false,_ source:String="reachy-camera")->RobotFrame {RobotFrame(source:source,state:"live",sequence:sequence,ageMs:age,jpeg:data,motors:motors,audio:false,recording:false)}
        XCTAssertNotNil(frame().image(after:0))
        XCTAssertNil(frame().image(after:1));XCTAssertNil(frame(2,1600).image(after:1));XCTAssertNil(frame(2,0,true).image(after:1));XCTAssertNil(frame(2,0,false,"unknown").image(after:1))
    }
    func testCameraOrientationUsesDeviceAngles() {
        XCTAssertEqual(CameraOrientation.quarterTurn(0),0) // External camera, no forced portrait rotation.
        XCTAssertEqual(CameraOrientation.quarterTurn(89.8),90)
        XCTAssertEqual(CameraOrientation.quarterTurn(180.2),180)
        XCTAssertEqual(CameraOrientation.quarterTurn(-90),270)
        XCTAssertEqual(CameraOrientation.quarterTurn(359.9),0)
    }
    #if os(iOS)
    func testStoppedCameraDoesNotRestartOnSessionEvents() {
        let camera=PhoneCamera()
        camera.stop()
        XCTAssertFalse(camera.visible);XCTAssertFalse(camera.requested)
        XCTAssertEqual(camera.hand.phase,"lost")
        NotificationCenter.default.post(name:AVCaptureSession.wasInterruptedNotification,object:camera.session)
        XCTAssertFalse(camera.requested) // An unsolicited session event never starts capture.
        XCTAssertEqual(camera.status,"Camera off · no recording")
    }
    #endif
    func testDepthProjectionAndInvalidSamples() {
        let k=simd_float3x3(SIMD3(500,0,0),SIMD3(0,500,0),SIMD3(500,500,1)), identity=matrix_identity_float4x4
        func project(_ uv:SIMD2<Float>,_ depth:Float=2,_ confidence:UInt8=2)->[Double]? {DepthProjection.target(uv:uv,depth:depth,confidence:confidence,intrinsics:k,imageSize:SIMD2(1000,1000),camera:identity,view:identity)}
        XCTAssertEqual(project(SIMD2(0.5,0.5)),[0,0,2])
        XCTAssertEqual(project(SIMD2(0.75,0.25)),[1,1,2])
        XCTAssertNil(project(SIMD2(0.5,0.5),.nan));XCTAssertNil(project(SIMD2(0.5,0.5),4));XCTAssertNil(project(SIMD2(0.5,0.5),2,0));XCTAssertNil(project(SIMD2(-1,0.5)))
    }
    func testSpatialPinchUsesDepthAndRequiresDebounce() {
        var filter=SpatialGesture()
        func points(_ gap:Float)->[SIMD3<Float>] {[SIMD3(0,-0.2,-0.4),SIMD3(0,-0.2,-0.4-gap),SIMD3(0,-0.3,-0.4),SIMD3(0,-0.22,-0.4),SIMD3(0.06,-0.25,-0.4)]}
        XCTAssertEqual(filter.update(time:1000,points:points(0.08)).phase,"open")
        XCTAssertEqual(filter.update(time:1070,points:points(0.005)).phase,"closing")
        XCTAssertEqual(filter.update(time:1160,points:points(0.005)).phase,"pinched")
        XCTAssertEqual(filter.update(time:1230,points:points(0.08)).phase,"open")
        XCTAssertEqual(filter.update(time:1600,points:points(0.005)).phase,"closing")
        XCTAssertEqual(filter.update(time:1700,points:[]).phase,"lost")
    }
    func testDepthProjectionCancelsWorldPoseAndTracksDisplayRotation() {
        let k=simd_float3x3(SIMD3(500,0,0),SIMD3(0,500,0),SIMD3(500,500,1))
        var camera=simd_float4x4(simd_quatf(angle:0.7,axis:SIMD3(0,1,0)))
        camera.columns.3=SIMD4(3,-2,5,1)
        let expected:[[Double]]=[[1,1,2],[-1,1,2],[-1,-1,2],[1,-1,2]]
        for quarter in 0..<4 {
            let display=simd_float4x4(simd_quatf(angle:Float(quarter)*Float.pi/2,axis:SIMD3(0,0,1)))
            let result=DepthProjection.target(uv:SIMD2(0.75,0.25),depth:2,confidence:2,
                intrinsics:k,imageSize:SIMD2(1000,1000),camera:camera,view:display*simd_inverse(camera))
            XCTAssertNotNil(result)
            guard let result=result else {continue}
            for axis in 0..<3 {XCTAssertEqual(result[axis],expected[quarter][axis],accuracy:0.00001)}
        }
        // A point behind the displayed camera must not become a drive target.
        let reversed=simd_float4x4(simd_quatf(angle:Float.pi,axis:SIMD3(0,1,0)))
        XCTAssertNil(DepthProjection.target(uv:SIMD2(0.5,0.5),depth:2,confidence:2,
            intrinsics:k,imageSize:SIMD2(1000,1000),camera:camera,view:reversed*simd_inverse(camera)))
    }
    func testSharedControllerSwitchBoundsAndStop() {
        var now=1000.0
        let model=OperatorModel(autoTick:false,clock:{now},isActive:{true})
        func frame(_ held:Bool,_ x:Double=0.7) {now += 70;model.acceptTarget(time:now,target:[x,0.1,1],targetId:"depth-target-01",held:held,source:"ios_lidar_target")}
        frame(true);XCTAssertFalse(model.state!.active)
        frame(false);frame(true)
        for _ in 0..<10 {frame(true)}
        XCTAssertTrue(model.state!.active);XCTAssertGreaterThan(model.state!.pose[0],0.1)
        model.selected="lamp";model.switchDevice();let stopped=model.state!.pose
        frame(true);XCTAssertFalse(model.state!.active);XCTAssertEqual(model.state!.pose,stopped)
        XCTAssertEqual(model.state!.intent.targetId,"depth-target-01")
        frame(false);for _ in 0..<30 {frame(true)}
        XCTAssertEqual(model.state!.aim.status,"unreachable");XCTAssertLessThanOrEqual(model.state!.pose[0],0.523599)
        frame(false);let released=model.state!.pose;now += 300;model.tick()
        XCTAssertFalse(model.state!.active);XCTAssertEqual(model.state!.pose,released)
        frame(true);XCTAssertFalse(model.state!.active)
        XCTAssertFalse(model.state!.hardware)
    }
    func testTouchActionOverrideAndFPV() {
        var now=1000.0
        let model=OperatorModel(autoTick:false,clock:{now},isActive:{true})
        model.handControl=false;model.manualAction="direct";model.choose("visitor")
        now += 20;model.tick();model.held=true
        for _ in 0..<50 {now += 20;model.tick()}
        XCTAssertEqual(model.state!.intent.action,"direct")
        XCTAssertEqual(model.state!.pose[2],0)
        XCTAssertTrue(model.simulation.fpvCamera === model.simulation.reachyFPV)
        model.stop();let pose=model.state!.pose;now += 100;model.tick();XCTAssertEqual(model.state!.pose,pose)
    }
    #if os(visionOS) && targetEnvironment(simulator)
    @MainActor func testSpatialProviderUnavailableInSimulator() async {
        let hands=SpatialHands();await hands.run()
        XCTAssertFalse(hands.active)
        XCTAssertEqual(hands.hand.phase,"lost")
    }
    #endif
    func testSimulatedDepthCapabilityIsUnavailable() {
        #if os(iOS) && targetEnvironment(simulator)
        XCTAssertFalse(LiDARTarget().supported)
        #endif
    }
}
