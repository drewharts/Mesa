//
//  MesaPinTapSheetTests.swift
//  locUITests
//
//  Opens the map-tab place detail sheet (the same presentation path as a pin tap) and
//  attaches screenshots at 0, 0.3, 0.6, 1.0 and 2.0 seconds so CI can show the sheet
//  stays at one height while content loads. Skips unless the CI test account is set.
//

import XCTest

final class MesaPinTapSheetTests: XCTestCase {
    private var app = XCUIApplication()
    private let timeout: TimeInterval = 30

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
        app.launch()
        let trigger = app.buttons[A11yID.UITest.presentPlaceDetail]
        XCTAssertTrue(trigger.waitForExistence(timeout: timeout), "UI test place-detail trigger did not appear (main UI not reached)")
    }

    func testPlaceDetailSheetStaysAtPinHeight() throws {
        let trigger = app.buttons[A11yID.UITest.presentPlaceDetail]
        trigger.tap()

        let title = app.staticTexts["Wenwen"]
        let sheet = app.descendants(matching: .any).matching(identifier: A11yID.Place.detail).firstMatch
        let appeared = title.waitForExistence(timeout: timeout) || sheet.waitForExistence(timeout: 2)
        if !appeared {
            attachScreenshot("pin-tap-sheet-missing")
        }
        XCTAssertTrue(appeared, "Place detail sheet did not appear (no Wenwen title or place.detail)")

        let delays: [(String, TimeInterval)] = [
            ("pin-tap-t0000ms", 0),
            ("pin-tap-t0300ms", 0.3),
            ("pin-tap-t0600ms", 0.3),
            ("pin-tap-t1000ms", 0.4),
            ("pin-tap-t2000ms", 1.0)
        ]
        for (name, wait) in delays {
            if wait > 0 {
                Thread.sleep(forTimeInterval: wait)
            }
            attachScreenshot(name)
        }

        XCTAssertTrue(app.staticTexts["Wenwen"].exists, "Place title should stay visible after content loads")
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
