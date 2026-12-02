//
//  PlaceTimesShotTests.swift
//  locUITests
//
//  THROWAWAY verification (screenshots branch only): drives the DEBUG PlaceTimesHarness, which renders the real
//  place detail times section over scripted data, and attaches screenshots of each state. Read-only; no network.
//

import XCTest

final class PlaceTimesShotTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    func testTimesThenPartyThenDay() throws {
        let app = launch("times")
        XCTAssertTrue(app.buttons["place.times.slot"].firstMatch.waitForExistence(timeout: 30))
        shot("01-times-default-2-people-today", app)
        choose(app, menu: "place.times.party", fallbackLabel: "2 people", item: "4 people")
        XCTAssertTrue(app.buttons["place.times.slot"].firstMatch.waitForExistence(timeout: 15))
        shot("02-party-4", app)
        choose(app, menu: "place.times.party", fallbackLabel: "4 people", item: "6 people")
        XCTAssertTrue(app.buttons["place.times.slot"].firstMatch.waitForExistence(timeout: 15))
        shot("03-party-6-fewer-times", app)
        choose(app, menu: "place.times.date", fallbackLabel: "Today", item: "Tomorrow")
        XCTAssertTrue(app.buttons["place.times.slot"].firstMatch.waitForExistence(timeout: 15))
        shot("04-tomorrow", app)
    }

    func testLoadingShimmer() throws {
        let app = launch("loading")
        XCTAssertTrue(app.descendants(matching: .any)["place.times.loading"].waitForExistence(timeout: 30))
        shot("05-loading-shimmer", app)
    }

    func testBothProviders() throws {
        let app = launch("both")
        XCTAssertTrue(app.buttons["place.times.slot"].firstMatch.waitForExistence(timeout: 30))
        shot("06-resy-and-opentable", app)
    }

    func testPassedThenTomorrow() throws {
        let app = launch("passed")
        XCTAssertTrue(app.buttons["place.times.tomorrow"].waitForExistence(timeout: 30))
        shot("07-tonight-passed", app)
        app.buttons["place.times.tomorrow"].tap()
        XCTAssertTrue(app.buttons["place.times.slot"].firstMatch.waitForExistence(timeout: 15))
        shot("08-after-see-tomorrow", app)
    }

    func testNone() throws {
        let app = launch("none")
        XCTAssertTrue(app.staticTexts["No tables left tonight for 2."].waitForExistence(timeout: 30))
        shot("09-none", app)
    }

    func testFailedThenRetry() throws {
        let app = launch("failed")
        XCTAssertTrue(app.buttons["place.times.retry"].waitForExistence(timeout: 30))
        shot("10-failed-quiet-retry", app)
        app.buttons["place.times.retry"].tap()
        XCTAssertTrue(app.buttons["place.times.slot"].firstMatch.waitForExistence(timeout: 15))
        shot("11-after-retry", app)
    }

    // MARK: - Helpers

    private func launch(_ scenario: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-PlaceTimesHarness", "-PlaceTimesScenario", scenario, "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        dismissSystemAlerts()
        return app
    }

    /// Opens a menu (by identifier, falling back to its current label) and picks an item.
    private func choose(_ app: XCUIApplication, menu: String, fallbackLabel: String, item: String) {
        let byId = app.buttons[menu]
        let trigger = byId.waitForExistence(timeout: 10) ? byId : app.buttons[fallbackLabel]
        trigger.tap()
        let entry = app.descendants(matching: .any).matching(identifier: item).firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "menu item \(item)")
        entry.tap()
    }

    /// The app underneath the harness asks for notifications and location; accept so the shots stay clean.
    private func dismissSystemAlerts() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0..<4 {
            var tapped = false
            for label in ["Allow While Using App", "Allow", "OK"] {
                let button = springboard.alerts.buttons[label]
                if button.waitForExistence(timeout: 2) { button.tap(); tapped = true; break }
            }
            if !tapped { break }
        }
    }

    private func shot(_ name: String, _ app: XCUIApplication) {
        dismissSystemAlerts()
        sleep(1)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
