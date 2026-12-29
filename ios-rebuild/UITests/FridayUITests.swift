import XCTest
import UIKit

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
        XCTAssertTrue(commands.waitForExistence(timeout:15), app.debugDescription)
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
    @MainActor func testMetalBendsOnlyNearbyPixels() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-GravityCalibration"]
        app.launch()
        let grid = app.descendants(matching:.any).matching(identifier:"gravity.grid").firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout:12))
        func region(_ image:UIImage,offset:CGFloat) throws -> Data {
            let source = try XCTUnwrap(image.cgImage)
            let k = CGFloat(source.width)/300
            let box = CGRect(x:offset*k,y:130*k,width:35*k,height:40*k).integral
            let crop = try XCTUnwrap(source.cropping(to:box))
            return try XCTUnwrap(UIImage(cgImage:crop).pngData())
        }
        let plain = grid.screenshot().image
        app.buttons["Bend"].tap()
        XCTAssertTrue(app.buttons["Restore"].waitForExistence(timeout:5))
        let bent = grid.screenshot().image
        app.buttons["Restore"].tap()
        XCTAssertTrue(app.buttons["Bend"].waitForExistence(timeout:5))
        let after = grid.screenshot().image
        XCTAssertNotEqual(try region(plain,offset:175),try region(bent,offset:175))
        XCTAssertEqual(try region(plain,offset:2),try region(bent,offset:2))
        XCTAssertEqual(try region(plain,offset:175),try region(after,offset:175))
    }
}
