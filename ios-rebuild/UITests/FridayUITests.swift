import XCTest
import UIKit

final class FridayUITests:XCTestCase {
    @MainActor private func tapWhenReady(_ element:XCUIElement,timeout:TimeInterval = 25) {
        XCTAssertTrue(element.waitForExistence(timeout:timeout))
        XCTAssertTrue(element.wait(for:\.isHittable,toEqual:true,timeout:timeout))
        element.tap()
    }
    @MainActor private func tapToday(_ id:String,app:XCUIApplication) {
        let button = app.buttons["today."+id].firstMatch
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout:30))
        if !button.waitForExistence(timeout:2) || !button.isHittable { app.swipeUp() }
        tapWhenReady(button)
    }
    @MainActor private func assertQuiet(_ app:XCUIApplication) {
        for id in ["friday.orb","friday.surface","guide.continue","guide.pause","verification.coverage"] {
            XCTAssertFalse(app.descendants(matching:.any).matching(identifier:id).firstMatch.exists,id)
        }
    }

    #if targetEnvironment(simulator)
    @MainActor func testGuidedSessionPauseResume() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FridayCheck","-FridayTouch","-GuidedCheck","-friday.greeting","NO","-friday.initiative.enabled","NO"]
        app.launchEnvironment["LIFE_TEST"] = UUID().uuidString
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout:30))
        assertQuiet(app)
        tapToday("settings",app:app)
        tapWhenReady(app.buttons["verification.open"].firstMatch)
        let start = app.buttons["guide.continue"].firstMatch
        let pause = app.buttons["guide.pause"].firstMatch
        for _ in 0..<2 {
            XCTAssertTrue(start.wait(for:\.isEnabled,toEqual:true,timeout:30))
            tapWhenReady(start)
            XCTAssertTrue(pause.wait(for:\.isHittable,toEqual:true,timeout:30))
            XCTAssertFalse(app.descendants(matching:.any).matching(identifier:"friday.surface").firstMatch.exists)
            pause.tap()
            XCTAssertTrue(pause.waitForNonExistence(timeout:10))
            XCTAssertTrue(start.wait(for:\.isHittable,toEqual:true,timeout:20))
        }
    }
    @MainActor func testMissionControlReviewGate() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FridayCheck","-FridayTouch","-mission.view","Tactical"]
        app.launchEnvironment["LIFE_TEST"] = UUID().uuidString
        app.launch()
        tapWhenReady(app.tabBars.buttons["Missions"])
        let create = app.buttons["Create mission"].firstMatch
        XCTAssertTrue(create.wait(for:\.isHittable,toEqual:true,timeout:25))
        create.tap()
        let save = app.buttons["Save for approval"].firstMatch
        if !save.exists { app.swipeUp() }
        XCTAssertTrue(save.waitForExistence(timeout:15))
        XCTAssertFalse(save.isEnabled)
    }

    @MainActor func testVerificationCenterOpensFromSettings() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FridayCheck","-FridayTouch"]
        app.launchEnvironment["LIFE_TEST"] = UUID().uuidString
        app.launch()
        tapToday("settings",app:app)
        let open = app.buttons["verification.open"].firstMatch
        XCTAssertTrue(open.wait(for:\.isHittable,toEqual:true,timeout:20))
        open.tap()
        XCTAssertTrue(app.navigationBars["Startup & Verification"].waitForExistence(timeout:20))
        XCTAssertTrue(app.descendants(matching:.any).matching(identifier:"verification.coverage").firstMatch.waitForExistence(timeout:20))
    }

    @MainActor func testAppearanceStudioEntry() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FridayCheck","-FridayTouch"]
        app.launch()
        tapToday("settings",app:app)
        let link = app.buttons["Appearance Studio and Live Editor"].firstMatch
        for _ in 0..<5 {
            if link.waitForExistence(timeout:2) && link.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(link.isHittable)
        link.tap()
        XCTAssertTrue(app.navigationBars["Appearance Studio"].waitForExistence(timeout:15))
        XCTAssertFalse(app.buttons["Apply"].firstMatch.isEnabled)
    }

    @MainActor private func captureLayout(_ name:String,app:XCUIApplication,controls:[XCUIElement]) {
        for (index,control) in controls.enumerated() {
            XCTAssertTrue(control.isHittable,name)
            XCTAssertTrue(app.frame.insetBy(dx:-1,dy:-1).contains(control.frame),name)
            for other in controls.dropFirst(index+1) {
                XCTAssertFalse(control.frame.insetBy(dx:1,dy:1).intersects(other.frame),name)
            }
        }
        let screenshot = app.screenshot()
        #if targetEnvironment(simulator)
        // CI runs only on a freshly erased simulator with an isolated test store.
        if ["Compact","Stage","Passage"].contains(name), app.launchArguments.contains("-FridayCheck"),
           app.launchEnvironment["LIFE_TEST"] != nil {
            let source = screenshot.image
            let size = CGSize(width:390,height:390*source.size.height/source.size.width)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let image = UIGraphicsImageRenderer(size:size,format:format).image { _ in
                source.draw(in:CGRect(origin:.zero,size:size))
            }
            if let data = image.jpegData(compressionQuality:0.84) {
                for part in data.base64EncodedString(options:.lineLength76Characters).split(whereSeparator: { $0.isNewline }) {
                    print("SURFACE-"+name+"-"+String(part))
                }
            }
        }
        #endif
        let capture = XCTAttachment(screenshot:screenshot)
        capture.name = "Layout-"+name
        capture.lifetime = .keepAlways
        add(capture)
    }

    @MainActor func testHomeActivityAndReturn() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FridayCheck","-FridayTouch"]
        app.launchEnvironment["LIFE_TEST"] = UUID().uuidString
        app.launch()
        let link = app.buttons["home.activity"].firstMatch
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout:30))
        if !link.waitForExistence(timeout:2) || !link.isHittable { app.swipeUp() }
        XCTAssertTrue(link.wait(for:\.isHittable,toEqual:true,timeout:10))
        captureLayout("Home",app:app,controls:[link,app.tabBars.buttons["Today"],app.tabBars.buttons["Friday"]])
        link.tap()
        let nav = app.navigationBars["Activity"]
        XCTAssertTrue(nav.waitForExistence(timeout:15))
        let picker = app.segmentedControls.firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout:10))
        let sections = ["Review","History","Now"]
        for section in sections {
            let button = picker.buttons[section]
            button.tap()
            XCTAssertTrue(button.isSelected)
            captureLayout("Activity-"+section,app:app,controls:sections.map { picker.buttons[$0] })
        }
        nav.buttons.element(boundBy:0).tap()
        XCTAssertTrue(link.waitForExistence(timeout:10))
    }

    @MainActor func testLifeSetupResume() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FridayCheck","-FridayTouch"]
        app.launchEnvironment["LIFE_TEST"] = UUID().uuidString
        for first in [true,false] {
            app.launch()
            tapToday("settings",app:app)
            let open = app.buttons["Friday Life Setup"].firstMatch
            XCTAssertTrue(open.waitForExistence(timeout:12))
            open.tap()
            let action = app.buttons[first ? "Quick setup" : "Continue unfinished setup"].firstMatch
            XCTAssertTrue(action.wait(for:\.isHittable,toEqual:true,timeout:20))
            action.tap()
            let prompt = app.staticTexts["life.question"].firstMatch
            XCTAssertTrue(prompt.waitForExistence(timeout:10))
            if first {
                XCTAssertEqual(prompt.label,"What should I call you?")
                let input = app.descendants(matching:.any).matching(identifier:"life.answer").firstMatch
                input.tap()
                input.typeText("Test Person")
                app.buttons["Review answer"].firstMatch.tap()
                app.buttons["Confirm answers"].firstMatch.tap()
            }
            XCTAssertTrue(prompt.wait(for:\.label,toEqual:"Do you currently work?",timeout:15))
            app.terminate()
        }
    }
    #endif

    @MainActor func testIsolatedRelaunch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["COMPASS_PROBE"] = UUID().uuidString
        app.launchArguments = ["-Probe","-ProbeWrite"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Probe saved"].waitForExistence(timeout:25),app.debugDescription)
        app.terminate()
        app.launchArguments = ["-Probe"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Probe restored"].waitForExistence(timeout:25),app.debugDescription)
    }
    @MainActor func testAssistantAndReplyControls() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FridayCheck","-FridayTouch"]
        app.launch()
        tapToday("reply",app:app)
        XCTAssertTrue(app.buttons["orbit.cancel"].waitForExistence(timeout:10))
        app.buttons["orbit.cancel"].tap()
        XCTAssertTrue(app.tabBars.buttons["Today"].wait(for:\.isSelected,toEqual:true,timeout:12))
        tapWhenReady(app.tabBars.buttons["Friday"])
        let commands = app.buttons["friday.commands"]
        XCTAssertTrue(commands.waitForExistence(timeout:15), app.debugDescription)
        XCTAssertTrue(app.buttons["friday.voice"].wait(for:\.isHittable,toEqual:true,timeout:8),app.debugDescription)
        commands.tap()
        let close = app.buttons["Close"]
        XCTAssertTrue(close.waitForExistence(timeout:5))
        close.tap()
        let minimize = app.buttons["friday.minimize"]
        XCTAssertTrue(minimize.waitForExistence(timeout:5))
        minimize.tap()
        XCTAssertTrue(app.tabBars.buttons["Today"].wait(for:\.isSelected,toEqual:true,timeout:10))
        app.tabBars.buttons["Friday"].tap()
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
    @MainActor func testPersonalWorkspaceConversations() {
        let app = XCUIApplication()
        app.launchArguments = ["-FridayCheck","-FridayCatalog","-singularity.page","YES","-compass.motion","NO","-singularity.speech","NO"]
        app.launch()
        let result = app.staticTexts["catalog.result"]
        XCTAssertTrue(result.waitForExistence(timeout:360),app.debugDescription)
        XCTAssertEqual(result.label,"Checked 65")
    }

    @MainActor func testSettingsAndEveryRootTabWithFriday() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FridayCheck","-FridayTouch"]
        app.launch()
        let tabs = app.tabBars
        tapToday("settings",app:app)
        let toggle = app.switches["friday.enabled"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout:12),app.debugDescription)
        XCTAssertTrue(toggle.isHittable,app.debugDescription)
        let initial = toggle.value as? String
        XCTAssertNotNil(initial)
        toggle.tap()
        XCTAssertNotEqual(toggle.value as? String,initial)
        toggle.tap()
        XCTAssertEqual(toggle.value as? String,initial)
        tapWhenReady(app.buttons["friday.preferences"])
        XCTAssertTrue(toggle.waitForNonExistence(timeout:8))
        tapWhenReady(app.navigationBars.firstMatch.buttons.element(boundBy:0))
        XCTAssertTrue(toggle.wait(for:\.isHittable,toEqual:true,timeout:10))
        tapWhenReady(app.buttons["Done"].firstMatch)
        for name in ["Life","Missions","Search","Today","Friday"] {
            let tab = tabs.buttons[name]
            tapWhenReady(tab)
            XCTAssertTrue(tab.wait(for:\.isSelected,toEqual:true,timeout:8),app.debugDescription)
        }
        let composer = app.descendants(matching:.any).matching(identifier:"friday.composer").firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout:10))
        composer.tap()
        composer.typeText("Friday input check")
        XCTAssertTrue(app.buttons["friday.send"].isEnabled)
    }

    @MainActor func testAwakeningGreetsOnceWithoutMicrophone() {
        let app = XCUIApplication()
        app.launchArguments = ["-FridayCheck","-FridayTouch","-FridayWakeCheck","-friday.startup","YES",
            "-compass.motion","NO",
            "-friday.greeting","YES","-friday.initiative.enabled","YES","-friday.initiative.quiet","NO",
            "-friday.initiative.receipts","empty","-friday.automic","NO","-singularity.speech","NO"]
        app.launchEnvironment["LIFE_TEST"] = UUID().uuidString
        // Exercise controls independently of the default 14-second reading timer.
        app.launchArguments += ["-gravity.readingSeconds","120"]
        app.launch()
        let pin = app.buttons["friday.bubble.pin"]
        continueAfterFailure = false
        XCTAssertTrue(pin.waitForExistence(timeout:30),app.debugDescription)
        XCTAssertTrue(pin.wait(for:\.isHittable,toEqual:true,timeout:8))
        XCTAssertTrue(app.descendants(matching:.any).matching(identifier:"friday.surface").firstMatch.exists)
        let greeting = app.staticTexts["today.greeting"].firstMatch
        XCTAssertTrue(greeting.waitForExistence(timeout:10))
        let row = ["pin","reply","mic","dismiss"].map { app.buttons["friday.bubble."+$0].firstMatch }
        for button in row {
            XCTAssertTrue(button.wait(for:\.isHittable,toEqual:true,timeout:5))
            XCTAssertGreaterThanOrEqual(button.frame.height,43)
            XCTAssertGreaterThanOrEqual(button.frame.width,43)
            XCTAssertLessThanOrEqual(button.frame.maxY,greeting.frame.minY)
        }
        captureLayout("Compact",app:app,controls:row)
        let initial = pin.frame
        XCTAssertTrue(app.frame.contains(initial))
        pin.tap()
        XCTAssertTrue(app.tabBars.buttons["Today"].isSelected)
        XCTAssertTrue(pin.wait(for:\.label,toEqual:"Unpin",timeout:6))
        XCTAssertFalse(app.buttons["friday.commands"].exists)
        app.buttons["friday.bubble.dismiss"].tap()
        XCTAssertTrue(pin.waitForNonExistence(timeout:10))
        XCTAssertFalse(pin.waitForExistence(timeout:3))
        assertQuiet(app)
    }

    @MainActor func testPinDismissReopenAndExpand() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FridayCheck","-FridayBubbleCheck"]
        app.launchEnvironment["LIFE_TEST"] = UUID().uuidString
        // Exercise controls independently of the default 14-second reading timer.
        app.launchArguments += ["-gravity.readingSeconds","120"]
        app.launch()
        let pin = app.buttons["friday.bubble.pin"]
        XCTAssertTrue(pin.waitForExistence(timeout:25),app.debugDescription)
        pin.tap()
        XCTAssertTrue(pin.wait(for:\.label,toEqual:"Unpin",timeout:6))
        app.buttons["friday.bubble.dismiss"].tap()
        XCTAssertTrue(pin.waitForNonExistence(timeout:10))
        tapToday("commands",app:app)
        let reopen = app.buttons["Reopen last dialogue"]
        XCTAssertTrue(reopen.waitForExistence(timeout:8),app.debugDescription)
        reopen.tap()
        XCTAssertTrue(pin.waitForExistence(timeout:8))
        XCTAssertEqual(pin.label,"Unpin")
        app.buttons["friday.bubble.expand"].tap()
        XCTAssertTrue(app.buttons["friday.commands"].waitForExistence(timeout:10))
    }

    @MainActor func testSurfaceReplyFocusesKeyboard() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FridayCheck","-FridayBubbleCheck"]
        app.launchEnvironment["LIFE_TEST"] = UUID().uuidString
        // Exercise controls independently of the default 14-second reading timer.
        app.launchArguments += ["-gravity.readingSeconds","120"]
        app.launch()
        let reply = app.buttons["friday.bubble.reply"]
        XCTAssertTrue(reply.waitForExistence(timeout:25))
        reply.tap()
        let composer = app.descendants(matching:.any).matching(identifier:"orbit.input").firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout:12))
        composer.typeText("List urgent tasks")
        let send = app.buttons["orbit.send"]
        XCTAssertTrue(send.isEnabled)
        send.tap()
        XCTAssertTrue(composer.waitForNonExistence(timeout:12))
        XCTAssertTrue(app.buttons["friday.bubble.reply"].waitForExistence(timeout:12))
        XCTAssertTrue(app.tabBars.buttons["Today"].isSelected)
    }

    @MainActor func testRepeatedReplyAndCancel() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FridayCheck","-FridayTouch"]
        app.launch()
        let field = app.descendants(matching:.any).matching(identifier:"orbit.input").firstMatch
        for _ in 0..<3 {
            tapToday("reply",app:app)
            XCTAssertTrue(field.waitForExistence(timeout:12))
            field.typeText("Test")
            let cancel = app.buttons["orbit.cancel"]
            XCTAssertTrue(cancel.wait(for:\.isHittable,toEqual:true,timeout:10))
            cancel.tap()
            XCTAssertTrue(field.waitForNonExistence(timeout:12))
            XCTAssertTrue(app.tabBars.buttons["Today"].isSelected)
        }
    }

    @MainActor func testLongConversationKeepsFullTextAsPassagesAdvance() {
        let app = XCUIApplication()
        app.launchArguments = ["-FridayCheck","-FridayBubbleCheck","-FridayLongReply","-gravity.bubbleSpeed","2"]
        app.launchEnvironment["LIFE_TEST"] = UUID().uuidString
        // Exercise controls independently of the default 14-second reading timer.
        app.launchArguments += ["-gravity.readingSeconds","120"]
        app.launch()
        let reply = app.buttons["friday.bubble.expand"]
        XCTAssertTrue(reply.waitForExistence(timeout:25))
        let expected = String(repeating:"Here is the next part of our conversation. ",count:5)
        XCTAssertEqual(reply.label.trimmingCharacters(in:.whitespaces),expected.trimmingCharacters(in:.whitespaces))
        let advanced = NSPredicate(format:"value BEGINSWITH 'Passage offset ' AND value != 'Passage offset 0'")
        let result = XCTNSPredicateExpectation(predicate:advanced,object:reply)
        // The reading policy deliberately pauses its clock when rendering stalls.
        XCTAssertEqual(XCTWaiter.wait(for:[result],timeout:45),.completed)
        XCTAssertEqual(reply.label.trimmingCharacters(in:.whitespaces),expected.trimmingCharacters(in:.whitespaces))
        let action = app.buttons["friday.bubble.reply"].firstMatch
        let ready = action.wait(for:\.isHittable,toEqual:true,timeout:10)
        captureLayout("Passage",app:app,controls:[action])
        XCTAssertTrue(ready)
        guard ready else { return }
        action.tap()
        let composer = app.descendants(matching:.any).matching(identifier:"orbit.input").firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout:12))
    }

    @MainActor func testNestedEditorsWithFriday() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FridayCheck","-FridayTouch","-FridayEditors"]
        app.launch()
        for (route,screen) in [("Travel checklist","Packing list"),("Time zones","Arrival calculator"),("Check-in","Daily check-in"),("Connection checks","Live checks")] {
            let link = app.buttons[route]
            XCTAssertTrue(link.waitForExistence(timeout:20))
            link.tap()
            let bar = app.navigationBars[screen]
            XCTAssertTrue(bar.waitForExistence(timeout:20))
            if route == "Travel checklist" {
                let item = app.buttons["pack.ID and travel documents"]
                XCTAssertTrue(item.waitForExistence(timeout:12))
                let initial = item.value as? String
                item.tap()
                XCTAssertNotEqual(item.value as? String,initial)
                item.tap()
                XCTAssertEqual(item.value as? String,initial)
            }
            if route == "Connection checks" {
                XCTAssertFalse(app.buttons["Check connections"].isEnabled)
            }
            bar.buttons.firstMatch.tap()
        }
    }

    @MainActor func testGlassControlsRemainInteractive() {
        let app = XCUIApplication()
        app.launchArguments = ["-FridayCheck","-FridayTouch"]
        app.launch()
        tapToday("settings",app:app)
        let slider = app.sliders["glass.transparency"]
        XCTAssertTrue(slider.waitForExistence(timeout:12))
        if !slider.isHittable { app.swipeUp() }
        XCTAssertTrue(slider.wait(for:\.isHittable,toEqual:true,timeout:15))
        let percent = app.staticTexts["glass.percent"]
        XCTAssertTrue(percent.waitForExistence(timeout:10))
        slider.coordinate(withNormalizedOffset:CGVector(dx:0.25,dy:0.5)).tap()
        let first = percent.label
        slider.coordinate(withNormalizedOffset:CGVector(dx:0.8,dy:0.5)).tap()
        let second = percent.label
        XCTAssertNotEqual(first,second)
        XCTAssertEqual(slider.value as? String,second)
        let thumb = slider.coordinate(withNormalizedOffset:CGVector(dx:0.80,dy:0.5))
        let left = slider.coordinate(withNormalizedOffset:CGVector(dx:0.35,dy:0.5))
        thumb.press(forDuration:0.18,thenDragTo:left,withVelocity:.slow,thenHoldForDuration:0.15)
        let saved = percent.label
        XCTAssertNotEqual(saved,second)
        XCTAssertNotEqual(saved,first)
        XCTAssertEqual(slider.value as? String,saved)
        tapWhenReady(app.buttons["Done"].firstMatch)
        tapToday("settings",app:app)
        if !percent.waitForExistence(timeout:3) || !percent.isHittable { app.swipeUp() }
        XCTAssertTrue(percent.wait(for:\.label,toEqual:saved,timeout:12))
        tapWhenReady(app.buttons["Done"].firstMatch)
        XCTAssertTrue(app.tabBars.buttons["Today"].wait(for:\.isSelected,toEqual:true,timeout:10))
    }

    @MainActor func testQuietLaunchAndTabs() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FridayCheck","-FridayTouch","-GuidedCheck","-friday.greeting","NO","-friday.initiative.enabled","NO"]
        app.launchEnvironment["LIFE_TEST"] = UUID().uuidString
        app.launch()
        for name in ["Today","Life","Friday","Missions","Search","Today"] {
            let tab = app.tabBars.buttons[name]
            tapWhenReady(tab)
            XCTAssertTrue(tab.wait(for:\.isSelected,toEqual:true,timeout:10))
            assertQuiet(app)
        }
    }

    #if targetEnvironment(simulator)
    @MainActor func testTodayAccessibilityLayouts() {
        continueAfterFailure = false
        let app = XCUIApplication()
        for style in ["Light","Dark"] {
            app.launchArguments = ["-FridayCheck","-FridayTouch","-GuidedCheck","-AppleInterfaceStyle",style,
                "-UIPreferredContentSizeCategoryName","UICTContentSizeCategoryAccessibilityXL",
                "-friday.greeting","NO","-friday.initiative.enabled","NO","-compass.motion","NO"]
            app.launchEnvironment["LIFE_TEST"] = UUID().uuidString
            app.launch()
            let settings = app.buttons["today.settings"].firstMatch
            XCTAssertTrue(settings.wait(for:\.isHittable,toEqual:true,timeout:30))
            assertQuiet(app)
            captureLayout("Today-"+style+"-AX",app:app,controls:[settings,app.tabBars.buttons["Today"],app.tabBars.buttons["Friday"]])
            settings.tap()
            tapWhenReady(app.buttons["Done"].firstMatch)
            tapToday("reply",app:app)
            tapWhenReady(app.buttons["orbit.cancel"])
            app.terminate()
        }
    }
    #endif

    @MainActor func testLocalPresentationReadsOnlySelectedMetric() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FridayCheck","-FridayTouch","-FridayPresentation","-compass.motion","NO"]
        app.launchEnvironment["LIFE_TEST"] = UUID().uuidString
        app.launch()
        tapWhenReady(app.tabBars.buttons["Friday"])
        tapWhenReady(app.buttons["friday.cinema"])
        let done = app.buttons["friday.stage.done"].firstMatch
        XCTAssertTrue(done.wait(for:\.isHittable,toEqual:true,timeout:15))
        let present = app.buttons["friday.presentation"].firstMatch
        XCTAssertTrue(present.wait(for:\.isHittable,toEqual:true,timeout:10))
        captureLayout("Stage",app:app,controls:[done,present])
        done.tap()
        XCTAssertTrue(app.buttons["friday.cinema"].wait(for:\.isHittable,toEqual:true,timeout:15))
        XCTAssertTrue(app.tabBars.buttons["Friday"].isSelected)
        tapWhenReady(app.tabBars.buttons["Today"])
        tapToday("commands",app:app)
        tapWhenReady(app.buttons["Presentation"].firstMatch)
        let menu = app.buttons["friday.presentation"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout:30))
        menu.tap()
        app.buttons["Water (oz)"].firstMatch.tap()
        let value = app.descendants(matching:.any).matching(identifier:"presentation.value").firstMatch
        XCTAssertTrue(value.waitForExistence(timeout:15))
        XCTAssertTrue(value.label.contains("31"))
        menu.tap()
        app.buttons["Expense"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["No records in either comparison period."].waitForExistence(timeout:12))
        XCTAssertFalse(value.exists)
    }

    @MainActor func testProfileAndReturnWithoutOverlay() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FridayCheck","-FridayTouch","-GuidedCheck","-friday.greeting","NO","-friday.initiative.enabled","NO"]
        app.launch()
        tapToday("profile",app:app)
        tapWhenReady(app.buttons["profile.close"].firstMatch)
        XCTAssertTrue(app.buttons["today.profile"].firstMatch.wait(for:\.isHittable,toEqual:true,timeout:15))
        assertQuiet(app)
    }

    @MainActor func testPresenceChangesWithActivityAndRestores() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-PresenceCalibration","-presence.automatic","NO","-presence.form","Portrait"]
        app.launch()
        let figure = app.descendants(matching:.any).matching(identifier:"presence.preview").firstMatch
        XCTAssertTrue(figure.waitForExistence(timeout:25))
        Thread.sleep(forTimeInterval:0.6)
        // Compare visible pixels inside the projection, excluding the
        // corner state badge, PNG encoding and subpixel edge variation.
        func sample(_ image:UIImage) throws -> [UInt8] {
            let source = try XCTUnwrap(image.cgImage)
            var values = [UInt8](repeating:0,count:96*96*4)
            try values.withUnsafeMutableBytes { (buffer:UnsafeMutableRawBufferPointer) in
                let gc = try XCTUnwrap(CGContext(data:buffer.baseAddress,width:96,height:96,bitsPerComponent:8,
                    bytesPerRow:384,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
                gc.interpolationQuality = .high
                gc.draw(source,in:CGRect(x:-12,y:-12,width:120,height:120))
            }
            return values
        }
        func difference(_ a:[UInt8],_ b:[UInt8]) -> Double {
            var total = 0
            for i in a.indices where i%4 != 3 { total += abs(Int(a[i])-Int(b[i])) }
            return Double(total)/(96*96*3)
        }
        let initial = try sample(figure.screenshot().image)
        XCTAssertGreaterThan(initial.enumerated().filter { $0.offset%4 != 3 && $0.element>32 }.count,1500)
        app.buttons["Change activity"].tap()
        XCTAssertTrue(app.buttons["Reset"].waitForExistence(timeout:10))
        Thread.sleep(forTimeInterval:0.6)
        let changed = difference(initial,try sample(figure.screenshot().image))
        XCTAssertGreaterThan(changed,1)
        app.buttons["Reset"].tap()
        XCTAssertTrue(app.buttons["Change activity"].waitForExistence(timeout:10))
        Thread.sleep(forTimeInterval:0.6)
        let restored = difference(initial,try sample(figure.screenshot().image))
        print("Projection mean RGB difference • activity",changed,"restored",restored)
        XCTAssertLessThan(restored,0.75)
        XCTAssertLessThan(restored,changed/4)
    }
}
