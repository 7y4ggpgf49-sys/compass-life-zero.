import XCTest

final class FridayUITests:XCTestCase {
    @MainActor func testAssistantAndRoamingControls() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FridayCheck","-FridayTouch","-singularity.roam","NO"]
        app.launch()
        let orb = app.descendants(matching:.any).matching(identifier:"friday.orb").firstMatch
        XCTAssertTrue(orb.waitForExistence(timeout:20))
        XCTAssertTrue(orb.isHittable)
        XCTAssertGreaterThanOrEqual(orb.frame.width,40)
        orb.tap()
        let commands = app.buttons["friday.commands"]
        XCTAssertTrue(commands.waitForExistence(timeout:8))
        XCTAssertTrue(app.buttons["friday.voice"].isHittable)
        commands.tap()
        let close = app.buttons["Close"]
        XCTAssertTrue(close.waitForExistence(timeout:5))
        close.tap()
        let minimize = app.buttons["friday.minimize"]
        XCTAssertTrue(minimize.waitForExistence(timeout:5))
        minimize.tap()
        XCTAssertTrue(orb.waitForExistence(timeout:5))
        app.tabBars.buttons["Assistant"].tap()
        XCTAssertTrue(commands.waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["Start voice request"].isHittable)
        let sample = app.buttons["Tomorrow’s schedule"]
        XCTAssertTrue(sample.waitForExistence(timeout:5))
        sample.tap()
        let send = app.buttons["friday.send"]
        XCTAssertTrue(send.isEnabled && send.isHittable)
        // Leave the sample unsent. No account or calendar access is needed.
        let shot = XCTAttachment(screenshot:app.screenshot())
        shot.lifetime = .keepAlways
        add(shot)
    }
}
