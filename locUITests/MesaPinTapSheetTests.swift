//
//  MesaPinTapSheetTests.swift
//  locUITests
//
//  Opens the map-tab place detail sheet (the same presentation path as a pin tap) and
//  attaches screenshots at 0, 0.3, 0.6, 1.0 and 2.0 seconds so CI can show the sheet
//  stays at one height while content loads. Then drags the fixed title-row header and
//  checks that the sheet height changes. Skips unless the CI test account is set.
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

        let sheet = app.descendants(matching: .any).matching(identifier: A11yID.Place.detail).firstMatch
        let title = placeTitle()
        let appeared = title.waitForExistence(timeout: timeout) || sheet.waitForExistence(timeout: 2)
        if !appeared {
            attachScreenshot("pin-tap-sheet-missing")
        }
        XCTAssertTrue(appeared, "Place detail sheet did not appear (no place.detail.title or place.detail)")

        // The title can exist off-screen when the header is laid out above the peek.
        // Fail immediately (and keep the first frame) if it is not actually in the sheet.
        attachScreenshot("pin-tap-t0000ms")
        let titleFrame = placeTitle().frame
        XCTAssertGreaterThan(
            titleFrame.minY,
            app.frame.height * 0.5,
            "Title should be visible in the peek from the first frame (title \(titleFrame), screen \(app.frame))"
        )
        XCTAssertGreaterThanOrEqual(
            titleFrame.minX,
            app.frame.minX - 8,
            "Title should not be clipped off the leading edge (title \(titleFrame), screen \(app.frame))"
        )
        XCTAssertGreaterThan(
            titleFrame.maxX,
            app.frame.minX + 80,
            "Title should have a visible width on screen (title \(titleFrame), screen \(app.frame))"
        )
        XCTAssertTrue(placeTitle().isHittable, "Title should be hittable in the peek from the first frame")

        let delays: [(String, TimeInterval)] = [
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

        XCTAssertTrue(placeTitle().exists, "Place title should stay visible after content loads")

        let header = app.descendants(matching: .any).matching(identifier: A11yID.Place.header).firstMatch
        let handle = header.exists ? header : placeTitle()
        XCTAssertTrue(handle.exists, "Title-row header should be on screen before dragging")

        let heightBefore = sheet.frame.height
        let headerYBefore = handle.frame.minY
        // Start on the left side of the title row (not on a trailing action button) and drag up.
        let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.3))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12))
        start.press(forDuration: 0.05, thenDragTo: end)
        Thread.sleep(forTimeInterval: 0.8)
        attachScreenshot("pin-tap-after-title-drag")

        let heightAfter = sheet.frame.height
        let headerYAfter = handle.frame.minY
        let enlarged = heightAfter > heightBefore + 40 || headerYAfter < headerYBefore - 40
        XCTAssertTrue(
            enlarged,
            "Dragging the title row should enlarge the sheet (height \(heightBefore) -> \(heightAfter), header minY \(headerYBefore) -> \(headerYAfter))"
        )
    }

    /// The title is a tappable control (opens Maps), not a static text, so query by identifier first.
    private func placeTitle() -> XCUIElement {
        let identified = app.descendants(matching: .any).matching(identifier: A11yID.Place.title).firstMatch
        if identified.exists { return identified }
        let namedButton = app.buttons["Wenwen"]
        if namedButton.exists { return namedButton }
        return identified
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
