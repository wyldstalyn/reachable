import XCTest

final class ReachableUITests:XCTestCase {
    let app=XCUIApplication()
    override func setUpWithError() throws {
        continueAfterFailure=false
        #if os(iOS)
        XCUIDevice.shared.orientation = .portrait
        #endif
        app.launch()
    }
    func capture(_ name:String) {let item=XCTAttachment(screenshot:app.screenshot());item.name=name;item.lifetime = .keepAlways;add(item)}
    func find(_ id:String)->XCUIElement {app.descendants(matching:.any).matching(identifier:id).firstMatch}
    override func tearDownWithError() throws {
        if (testRun?.failureCount ?? 0)>0 {capture("failure")}
    }
    func show(_ element:XCUIElement,up:Bool=true) {
        for _ in 0..<10 {
            let window=app.windows.firstMatch.frame,frame=element.frame
            var top=window.minY+40,bottom=window.maxY-30
            let clutch=find("clutch")
            // The fixed drive control already sits inside the app's safe area.
            // Do not subtract a second phone-sized bottom inset on iPad.
            if element.identifier == "clutch" {top=window.minY;bottom=window.maxY}
            if clutch.exists,element.identifier != "clutch" {bottom=min(bottom,clutch.frame.minY-10)}
            if app.keyboards.firstMatch.exists {bottom=min(bottom,app.keyboards.firstMatch.frame.minY-10)}
            if window.height<100 {top = -.infinity;bottom = .infinity}
            if element.isHittable,frame.minY>=top,frame.maxY<=bottom {return}
            // visionOS requires the scroll view's scene. On iOS the app's
            // viewport gives stable swipes across rotation and fixed insets.
            #if os(visionOS)
            let scroll=app.scrollViews.firstMatch
            #else
            let scroll:XCUIElement=app
            #endif
            if frame.minY<top {scroll.swipeDown()}
            else if frame.maxY>bottom {scroll.swipeUp()}
            else if up {scroll.swipeUp()} else {scroll.swipeDown()}
        }
        XCTFail("Control is not fully visible: \(element)")
    }
    func yaw()->Double {
        let label=find("pose-readout").label
        return Double(label.components(separatedBy:"command ").last?.components(separatedBy:"°").first ?? "") ?? .nan
    }
    func testTouchAimSwitchLimitsAndRelease() {
        XCTAssertTrue(app.staticTexts["Reachable"].waitForExistence(timeout:20));capture("01-launch")
        app.buttons["Robot FPV"].tap()
        let exhibit=app.buttons["Exhibit"];show(exhibit);exhibit.tap()
        let direct=app.buttons["Direct attention"];show(direct,up:false);direct.tap()
        let clutch=find("clutch");show(clutch);clutch.press(forDuration:1.3)
        XCTAssertGreaterThan(yaw(),5,find("interruption").label)
        XCTAssertTrue(find("command-state").label.contains("STOPPED"))
        let released=find("pose-readout").label
        RunLoop.current.run(until:Date().addingTimeInterval(0.35))
        XCTAssertEqual(find("pose-readout").label,released);capture("02-reachy-released")
        let lamp=app.buttons["Autonomous Lamp"];show(lamp,up:false);lamp.tap()
        XCTAssertTrue(find("target-id").label.contains("exhibit-02"))
        XCTAssertTrue(app.staticTexts["LAMP AIM · VIRTUAL"].exists)
        let limit=app.buttons["Limit test"];show(limit);limit.tap();show(clutch);clutch.press(forDuration:1.5)
        XCTAssertEqual(find("aim-status").label,"UNREACHABLE")
        XCTAssertLessThanOrEqual(abs(yaw()),30.01)
        XCTAssertTrue(find("command-state").label.contains("STOPPED"));capture("03-lamp-limit")
        let stop=find("stop");show(stop,up:false);stop.tap();XCTAssertTrue(find("command-state").label.contains("STOPPED"))
    }
    func testRobotVideoFixtureReceiptAndStop() throws {
        // Run native/scripts/fpv_test_server.py for this opt-in loopback fixture.
        let ready=expectation(description:"fixture relay available")
        var available=false
        var request=URLRequest(url:URL(string:"http://127.0.0.1:18766/frame")!);request.timeoutInterval=2
        request.setValue("Bearer synthetic-test-token",forHTTPHeaderField:"Authorization")
        URLSession.shared.dataTask(with:request) {data,response,_ in available=(response as? HTTPURLResponse)?.statusCode==200;ready.fulfill()}.resume()
        wait(for:[ready],timeout:4)
        try XCTSkipUnless(available,"Start the synthetic loopback relay to exercise video receipt")
        let poseBeforeEditing=find("pose-readout").label
        let address=find("relay-address");show(address);address.tap()
        XCTAssertFalse(find("clutch").exists,"Drive control must not overlap connection editing")
        app.buttons["Clear relay address"].tap();address.typeText("http://127.0.0.1:18766")
        address.typeText("\n") // Next focuses the token and scrolls it above the keyboard.
        let token=find("relay-token");XCTAssertTrue(token.isHittable);token.typeText("synthetic-test-token")
        capture("06a-connection-editing")
        XCTAssertFalse(find("clutch").exists)
        XCTAssertEqual(find("pose-readout").label,poseBeforeEditing,"Typing must never drive the simulation")
        token.typeText("\n") // Done restores the drive control after editing.
        XCTAssertTrue(find("clutch").waitForExistence(timeout:5))
        let start=app.buttons["Start robot video"];show(start);start.tap()
        XCTAssertTrue(app.staticTexts["SYNTHETIC video fixture · not robot footage"].waitForExistence(timeout:12))
        XCTAssertTrue(find("robot-video-image").exists);capture("06-synthetic-robot-video")
        app.buttons["Stop robot video"].tap()
        XCTAssertEqual(find("robot-video-status").label,"Robot video off")
        XCTAssertFalse(find("robot-video-image").exists)
    }
    #if os(iOS)
    func testLandscapeTouchControlRemainsReachable() {
        XCUIDevice.shared.orientation = .landscapeLeft
        let exhibit=app.buttons["Exhibit"];show(exhibit);exhibit.tap()
        let clutch=find("clutch");XCTAssertTrue(clutch.isHittable)
        clutch.press(forDuration:1.3)
        XCTAssertGreaterThan(yaw(),5,find("interruption").label)
        XCTAssertTrue(find("command-state").label.contains("STOPPED"))
        capture("07-landscape-released")
        XCUIDevice.shared.orientation = .portrait
    }
    func testUnavailableSensorsAreExplicitInSimulator() {
        let depth=app.buttons["LiDAR target"];show(depth);depth.tap()
        let start=app.buttons["Start LiDAR"];show(start)
        XCTAssertFalse(start.isEnabled)
        XCTAssertTrue(app.staticTexts["LiDAR unavailable · use touch or camera hand"].exists);capture("04-lidar-unavailable")
        let camera=app.buttons["Camera hand"];show(camera,up:false);camera.tap()
        let startCamera=app.buttons["Start camera"];show(startCamera);startCamera.tap()
        XCTAssertTrue(app.staticTexts["No camera available on this device/simulator"].waitForExistence(timeout:10));capture("05-camera-unavailable")
    }
    #else
    func testSpatialModeIsExplicitInSimulator() {
        let spatial=app.buttons["Spatial hand"];show(spatial);spatial.tap()
        let start=app.buttons["Start spatial hands"];show(start);XCTAssertFalse(start.isEnabled)
        XCTAssertTrue(app.staticTexts["Spatial hand tracking unavailable in this environment"].waitForExistence(timeout:15));capture("04-spatial-unavailable")
        app.buttons["Stop spatial hands"].tap()
    }
    #endif
}
