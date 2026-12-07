//
//  MesaPinTapAnimationTests.swift
//  locUITests
//
//  Presents the map-tab place detail sheet with animations ON, then swaps to a
//  second place while the sheet is open. Paired with ci/record_pin_tap_anim.sh,
//  which records the simulator during this test. Skips unless the CI test
//  account is set. Does not replace MesaPinTapSheetTests (animations off).
//

import XCTest

final class MesaPinTapAnimationTests: XCTestCase {
    private var app = XCUIApplication()
    private let timeout: TimeInterval = 45

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let email = env["TEST_ACCOUNT_EMAIL"], !email.isEmpty,
              let password = env["TEST_ACCOUNT_PASSWORD"], !password.isEmpty else {
            throw XCTSkip("TEST_ACCOUNT_EMAIL / TEST_ACCOUNT_PASSWORD not set")
        }
        app = XCUIApplication()
        app.launchEnvironment["UITEST_EMAIL"] = email
        app.launchEnvironment["UITEST_PASSWORD"] = password
        app.launchEnvironment["UITEST_PRESENT_PLACE_DETAIL"] = "1"
        app.launchEnvironment["UITEST_ENABLE_ANIMATIONS"] = "1"
        app.launch()
        let trigger = app.buttons[A11yID.UITest.presentPlaceDetail]
        XCTAssertTrue(trigger.waitForExistence(timeout: timeout), "UI test place-detail trigger did not appear (main UI not reached)")
    }

    func testPinTapAndSecondPinWithAnimationsOn() throws {
        let first = app.buttons[A11yID.UITest.presentPlaceDetail]
        let second = app.buttons[A11yID.UITest.presentSecondPlaceDetail]
        XCTAssertTrue(second.waitForExistence(timeout: timeout), "Second-place trigger did not appear")

        // Let the recorder settle on the idle map before the first present.
        Thread.sleep(forTimeInterval: 0.8)
        first.tap()

        let title = placeTitle()
        let appeared = title.waitForExistence(timeout: timeout)
        XCTAssertTrue(appeared, "Place detail title did not appear after the first present")
        Thread.sleep(forTimeInterval: 1.6)

        // Prefer a real second map annotation if one is hittable; otherwise use the hook.
        let tappedRealPin = tapAnotherVisibleAnnotation()
        if !tappedRealPin {
            second.tap()
        }
        Thread.sleep(forTimeInterval: 1.6)

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = tappedRealPin ? "pin-anim-after-second-annotation" : "pin-anim-after-second-hook"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func placeTitle() -> XCUIElement {
        let identified = app.descendants(matching: .any).matching(identifier: A11yID.Place.title).firstMatch
        if identified.exists { return identified }
        let namedButton = app.buttons["Wenwen"]
        if namedButton.exists { return namedButton }
        return identified
    }

    /// Tries to tap a visible map annotation that is not the current title control or the test hooks.
    private func tapAnotherVisibleAnnotation() -> Bool {
        let hooks: Set<String> = [
            A11yID.UITest.presentPlaceDetail,
            A11yID.UITest.presentSecondPlaceDetail,
            A11yID.Place.title,
            A11yID.Place.header,
            A11yID.Place.detail,
            "map.placesHere"
        ]
        let candidates = app.descendants(matching: .any).matching(NSPredicate(format: "isHittable == 1"))
        let count = min(candidates.count, 40)
        for i in 0..<count {
            let el = candidates.element(boundBy: i)
            let id = el.identifier
            let label = el.label
            if hooks.contains(id) { continue }
            if label == "Wenwen" || label == "Present place detail" || label == "Present second place detail" { continue }
            let frame = el.frame
            // Annotations sit in the map above the peek (~0.29 of height).
            guard frame.minY > 80, frame.maxY < app.frame.height * 0.65, frame.width < 80, frame.height < 80 else {
                continue
            }
            el.tap()
            return true
        }
        return false
    }
}
