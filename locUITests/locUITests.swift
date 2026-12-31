//
//  locUITests.swift
//  locUITests
//
//  Created by Andrew Hartsfield II on 7/13/24.
//

import XCTest

final class locUITests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.

        // In UI tests it is usually best to stop immediately when a failure occurs.
        continueAfterFailure = false

        // In UI tests it’s important to set the initial state - such as interface orientation - required for your tests before they run. The setUp method is a good place to do this.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    func testExample() throws {
        // UI tests must launch the application that they test.
        let app = XCUIApplication()
        app.launch()

        // Use XCTAssert and related functions to verify your tests produce the correct results.
    }

    func testLaunchPerformance() throws {
        if #available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 7.0, *) {
            // This measures how long it takes to launch your application.
            measure(metrics: [XCTApplicationLaunchMetric()]) {
                XCUIApplication().launch()
            }
        }
    }
    // MARK: - Search keyword flow

    /// Opens search, types "bar" and then "tea", and records the keyword suggestion rows.
    func testSearchKeywordSuggestions() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let email = env["TEST_ACCOUNT_EMAIL"], !email.isEmpty,
              let password = env["TEST_ACCOUNT_PASSWORD"], !password.isEmpty else {
            throw XCTSkip("TEST_ACCOUNT_EMAIL / TEST_ACCOUNT_PASSWORD not set")
        }
        let app = XCUIApplication()
        app.launchEnvironment["UITEST_EMAIL"] = email
        app.launchEnvironment["UITEST_PASSWORD"] = password
        app.launch()
        defer { app.terminate() }

        let mapSearch = app.descendants(matching: .any).matching(identifier: A11yID.Search.mapBar).firstMatch
        let deadline = Date().addingTimeInterval(60)
        while Date() < deadline {
            if mapSearch.exists && mapSearch.isHittable { break }
            let ids = ["onboarding.suggested.done", "onboarding.contacts.decline", "import.photos.tooltip.dismiss", "import.cancel"]
            for id in ids {
                let button = app.descendants(matching: .any).matching(identifier: id).firstMatch
                if button.exists && button.isHittable { button.tap() }
            }
            for label in ["Not Now", "Skip", "Later", "Done", "Maybe Later"] {
                let button = app.buttons[label]
                if button.exists && button.isHittable { button.tap() }
            }
            let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            let allow = springboard.buttons["Allow While Using App"]
            if allow.exists { allow.tap() }
            sleep(2)
        }
        guard mapSearch.exists && mapSearch.isHittable else {
            attachSearchScreenshot(app, "search-failure-map")
            XCTFail("Map search bar did not appear")
            return
        }
        attachSearchScreenshot(app, "search-01-map")

        for (index, query) in ["bar", "tea"].enumerated() {
            let step = index == 0 ? 2 : 6
            mapSearch.tap()
            let field = app.textFields[A11yID.Search.field]
            guard field.waitForExistence(timeout: 15) else {
                attachSearchScreenshot(app, "search-failure-open-" + query)
                XCTFail("Search field did not appear")
                return
            }
            attachSearchScreenshot(app, String(format: "search-%02d-", step) + query + "-open")
            field.tap()
            field.typeText(query)

            let row = app.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", [
                "Barbecue nearby", "Bar nearby", "Steak nearby", "Tea nearby"
            ])).firstMatch
            guard row.waitForExistence(timeout: 30) else {
                attachSearchScreenshot(app, "search-failure-results-" + query)
                XCTFail("No keyword suggestion appeared for " + query)
                return
            }
            Thread.sleep(forTimeInterval: 2)
            attachSearchScreenshot(app, String(format: "search-%02d-", step + 1) + query + "-typed")

            for _ in 0..<10 {
                if searchElementVisible(row, app: app) { break }
                let keyboard = app.keyboards.firstMatch
                let bottom = keyboard.exists ? keyboard.frame.minY : app.frame.maxY
                let origin = app.coordinate(withNormalizedOffset: .zero)
                let startY = bottom - 65
                let endY = max(210, startY - 220)
                origin.withOffset(CGVector(dx: app.frame.width / 2, dy: startY))
                    .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: app.frame.width / 2, dy: endY)))
                Thread.sleep(forTimeInterval: 0.7)
            }
            let visible = searchElementVisible(row, app: app)
            attachSearchScreenshot(app, String(format: "search-%02d-", step + 2) + query + "-suggestion")
            XCTAssertTrue(visible, "Keyword suggestion for " + query + " is not visible")

            if visible {
                row.tap()
                Thread.sleep(forTimeInterval: 0.8)
            }
            attachSearchScreenshot(app, String(format: "search-%02d-", step + 3) + query + "-expanded")
            let label = row.exists ? row.label : ""
            print("SEARCH_KEYWORD_RESULT query=" + query + " label=" + label)
            if env["SEARCH_EXPECT_FIXED"] == "1" {
                XCTAssertEqual(label, query == "bar" ? "Bar nearby" : "Tea nearby")
            }
            app.buttons[A11yID.Search.cancel].tap()
            XCTAssertTrue(mapSearch.waitForExistence(timeout: 10))
        }
    }

    /// Returns whether an element is fully visible above the keyboard.
    private func searchElementVisible(_ element: XCUIElement, app: XCUIApplication) -> Bool {
        guard element.exists else { return false }
        let frame = element.frame
        let keyboard = app.keyboards.firstMatch
        let bottom = keyboard.exists ? min(app.frame.maxY, keyboard.frame.minY - 40) : app.frame.maxY - 20
        return !frame.isEmpty && frame.minY > 150 && frame.maxY < bottom && element.isHittable
    }

    /// Attaches a search flow screenshot that survives passing runs.
    private func attachSearchScreenshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

extension locUITests {
    /// Opens a place without a user location, then delivers a location while the same place stays open.
    func testTravelTimeWhenLocationArrives() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let email = env["TEST_ACCOUNT_EMAIL"], !email.isEmpty,
              let password = env["TEST_ACCOUNT_PASSWORD"], !password.isEmpty else {
            throw XCTSkip("TEST_ACCOUNT_EMAIL / TEST_ACCOUNT_PASSWORD not set")
        }
        let fixed = env["TRAVEL_EXPECT_FIXED"] == "1"
        let app = launchTravelTest(email: email, password: password, mode: "delayed")
        defer { app.terminate() }

        attachTravelScreenshot(app, "travel-01-map")
        openTravelPlace(app)
        attachTravelScreenshot(app, "travel-02-place-peek")

        let header = app.descendants(matching: .any).matching(identifier: A11yID.Place.header).firstMatch
        let title = app.descendants(matching: .any).matching(identifier: A11yID.Place.title).firstMatch
        let handle = header.exists ? header : (title.exists ? title : app.buttons["Wenwen"].firstMatch)
        handle.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.3))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)))
        Thread.sleep(forTimeInterval: 1)
        attachTravelScreenshot(app, "travel-03-no-location")
        if fixed {
            XCTAssertFalse(app.staticTexts["Calculating..."].exists, "No location should not leave a stuck calculating label")
        } else {
            XCTAssertTrue(app.staticTexts["Calculating..."].exists)
        }

        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName("mesa.uitest.location" as CFString),
            nil,
            nil,
            true
        )
        let time = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[0-9]+[+]? min")).firstMatch
        if fixed {
            let appeared = time.waitForExistence(timeout: 30)
            attachTravelScreenshot(app, "travel-04-location-arrived")
            XCTAssertTrue(appeared, "Travel time should appear when the user's location arrives")
        } else {
            Thread.sleep(forTimeInterval: 4)
            attachTravelScreenshot(app, "travel-04-location-arrived")
            XCTAssertTrue(app.staticTexts["Calculating..."].exists)
        }

        app.terminate()
        let noCoordinates = launchTravelTest(email: email, password: password, mode: "unavailable")
        defer { noCoordinates.terminate() }
        openTravelPlace(noCoordinates)
        attachTravelScreenshot(noCoordinates, "travel-05-no-coordinates")
        if fixed {
            XCTAssertFalse(noCoordinates.staticTexts["Calculating..."].exists)
        } else {
            XCTAssertTrue(noCoordinates.staticTexts["Calculating..."].exists)
        }
    }

    /// Launches the signed-in app with controlled location availability.
    private func launchTravelTest(email: String, password: String, mode: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["UITEST_EMAIL"] = email
        app.launchEnvironment["UITEST_PASSWORD"] = password
        app.launchEnvironment["UITEST_PRESENT_PLACE_DETAIL"] = "1"
        app.launchEnvironment["UITEST_LOCATION"] = mode
        app.launch()
        let trigger = app.buttons[A11yID.UITest.presentPlaceDetail]
        XCTAssertTrue(trigger.waitForExistence(timeout: 45), "Place detail trigger did not appear")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.buttons["Allow While Using App"]
        if allow.exists { allow.tap() }
        return app
    }

    /// Opens the fixture place through the map-tab place sheet.
    private func openTravelPlace(_ app: XCUIApplication) {
        app.buttons[A11yID.UITest.presentPlaceDetail].tap()
        let title = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == %@ OR label == %@", A11yID.Place.title, "Wenwen")
        ).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 30), "Place detail did not open")
        Thread.sleep(forTimeInterval: 2)
    }

    /// Attaches a travel-time flow screenshot that survives passing runs.
    private func attachTravelScreenshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
