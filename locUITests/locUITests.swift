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
        if env["SEARCH_DELAY_PIZZA"] == "1" {
            app.launchEnvironment["UITEST_DELAY_PIZZA_SEARCH"] = "1"
        }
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
            if query == "tea" && visible {
                Thread.sleep(forTimeInterval: 1)
                let nearby = app.buttons.matching(identifier: A11yID.Search.nearbyPlace).firstMatch
                let nearbyExists = nearby.exists
                let nearbyVisible = nearbyExists && searchElementVisible(nearby, app: app)
                print("SEARCH_NEARBY_RESULT exists=" + String(nearbyExists) + " visible=" + String(nearbyVisible)
                      + " keyboard=" + String(app.keyboards.firstMatch.exists))
                if env["SEARCH_NEARBY_EXPECT_FIXED"] == "1" {
                    XCTAssertTrue(nearbyVisible, "Expanding nearby search results should reveal a nearby place")
                    XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "Keyboard should close when browsing nearby places")
                }

                let toggle = app.buttons[A11yID.Search.nearbyToggle]
                XCTAssertTrue(toggle.exists && toggle.isHittable, "Nearby toggle should remain available")
                toggle.tap()
                XCTAssertTrue(nearby.waitForNonExistence(timeout: 5), "Collapsing nearby results should hide them")
                Thread.sleep(forTimeInterval: 0.8)
                attachSearchScreenshot(app, "search-10-tea-collapsed")

                field.tap()
                XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "Tapping search should reopen the keyboard")
                XCTAssertEqual(field.value as? String, query)
                Thread.sleep(forTimeInterval: 1)
                attachSearchScreenshot(app, "search-11-tea-refocused")
            }
            print("SEARCH_KEYWORD_RESULT query=" + query + " label=" + label)
            if env["SEARCH_EXPECT_FIXED"] == "1" {
                XCTAssertEqual(label, query == "bar" ? "Bar nearby" : "Tea nearby")
            }
            app.buttons[A11yID.Search.cancel].tap()
            XCTAssertTrue(mapSearch.waitForExistence(timeout: 10))
        }

        checkErasingSearch(app, mapSearch: mapSearch, expectFixed: env["SEARCH_ERASE_EXPECT_FIXED"] == "1")
    }

    /// Erases a completed search one character at a time and records the resulting screen.
    private func checkErasingSearch(_ app: XCUIApplication, mapSearch: XCUIElement, expectFixed: Bool) {
        attachSearchScreenshot(app, "search-erase-01-map")
        mapSearch.tap()
        let field = app.textFields[A11yID.Search.field]
        XCTAssertTrue(field.waitForExistence(timeout: 15), "Search field should open")
        attachSearchScreenshot(app, "search-erase-02-open")

        field.tap()
        field.typeText("tea")
        let nearby = app.buttons[A11yID.Search.nearbyToggle]
        XCTAssertTrue(nearby.waitForExistence(timeout: 30), "Searching for tea should show its nearby category")
        Thread.sleep(forTimeInterval: 1)
        attachSearchScreenshot(app, "search-erase-03-results")

        let delete = XCUIKeyboardKey.delete.rawValue
        field.typeText(delete + delete)
        XCTAssertEqual(field.value as? String, "t")
        Thread.sleep(forTimeInterval: 2)
        attachSearchScreenshot(app, "search-erase-04-one-character")
        print("SEARCH_ERASE_RESULT oneCharacterNearby=" + String(nearby.exists))
        if expectFixed {
            XCTAssertFalse(nearby.exists, "Erasing the search to one character should remove the previous category")
            XCTAssertTrue(app.staticTexts["Search for places"].exists, "One character should show the initial search prompt")
        }

        field.typeText("ea")
        XCTAssertEqual(field.value as? String, "tea")
        XCTAssertTrue(nearby.waitForExistence(timeout: 30), "Completing the query again should restore results")
        Thread.sleep(forTimeInterval: 1)
        attachSearchScreenshot(app, "search-erase-05-restored")

        field.typeText(delete + delete + delete)
        Thread.sleep(forTimeInterval: 2)
        attachSearchScreenshot(app, "search-erase-06-cleared")
        XCTAssertFalse(nearby.exists, "Clearing the search should remove the previous category")

        if ProcessInfo.processInfo.environment["SEARCH_DELAY_PIZZA"] == "1" {
            field.typeText("pizza")
            Thread.sleep(forTimeInterval: 2)
            attachSearchScreenshot(app, "search-erase-07-loading")
            field.typeText(String(repeating: delete, count: 5))
            Thread.sleep(forTimeInterval: 16)
            attachSearchScreenshot(app, "search-erase-08-after-late-response")
            let stale = app.staticTexts["Places"].exists || nearby.exists
            print("SEARCH_ERASE_LATE_RESULT stale=" + String(stale) + " field=" + String(describing: field.value))
            if expectFixed {
                XCTAssertFalse(stale, "A search response arriving after clearing should not restore old results")
            }
        }

        app.buttons[A11yID.Search.cancel].tap()
        XCTAssertTrue(mapSearch.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        attachSearchScreenshot(app, "search-erase-09-cancelled")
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

extension locUITests {
    /// Filters the full-screen list search to Shared, leaves it, and checks that Profile shows all lists again.
    func testProfileListsAfterSharedFilter() throws {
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

        let profile = app.descendants(matching: .any).matching(identifier: A11yID.Tab.profile).firstMatch
        let deadline = Date().addingTimeInterval(60)
        while Date() < deadline {
            if profile.exists && profile.isHittable { break }
            for id in ["onboarding.suggested.done", "onboarding.contacts.decline", "import.photos.tooltip.dismiss", "import.cancel"] {
                let button = app.descendants(matching: .any).matching(identifier: id).firstMatch
                if button.exists && button.isHittable { button.tap() }
            }
            for label in ["Not Now", "Skip", "Later", "Done", "Maybe Later"] {
                let button = app.buttons[label]
                if button.exists && button.isHittable { button.tap() }
            }
            let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow While Using App"]
            if allow.exists { allow.tap() }
            sleep(2)
        }
        XCTAssertTrue(profile.exists && profile.isHittable, "Main tab bar did not appear")
        attachProfileListsScreenshot(app, "profile-lists-01-map")
        profile.tap()

        let list = app.descendants(matching: .any)
            .matching(identifier: A11yID.Profile.listRow)
            .matching(NSPredicate(format: "label CONTAINS %@", "CI Test List")).firstMatch
        let search = app.staticTexts["Search lists..."].firstMatch
        guard list.waitForExistence(timeout: 30), search.waitForExistence(timeout: 10) else {
            attachProfileListsScreenshot(app, "profile-lists-failure-profile")
            XCTFail("CI Test List or list search missing from Profile")
            return
        }
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.70))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.45))
        start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
        sleep(1)
        attachProfileListsScreenshot(app, "profile-lists-02-profile")

        search.tap()
        let shared = app.buttons["Shared"].firstMatch
        let all = app.buttons["All"].firstMatch
        XCTAssertTrue(shared.waitForExistence(timeout: 15), "Shared filter did not appear")
        XCTAssertTrue(list.waitForExistence(timeout: 15), "CI Test List missing from list search")
        sleep(1)
        attachProfileListsScreenshot(app, "profile-lists-03-search")

        shared.tap()
        let create = app.staticTexts["Create List"].firstMatch
        let hidden = create.waitForExistence(timeout: 10)
        sleep(1)
        attachProfileListsScreenshot(app, "profile-lists-04-shared")
        XCTAssertTrue(hidden, "Shared filter did not hide the unshared CI Test List")

        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(shared.waitForNonExistence(timeout: 10), "List search did not close")
        _ = list.waitForExistence(timeout: 10)
        sleep(2)
        attachProfileListsScreenshot(app, "profile-lists-05-returned")
        XCTAssertTrue(list.exists && list.isHittable, "Profile should show CI Test List after leaving the Shared filter")

        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        XCTAssertTrue(shared.waitForExistence(timeout: 15))
        sleep(2)
        attachProfileListsScreenshot(app, "profile-lists-06-reopened")
        XCTAssertTrue(list.exists && list.isHittable, "Reopened list search should show all lists")

        shared.tap()
        XCTAssertTrue(create.waitForExistence(timeout: 10), "Shared filter should hide the unshared CI Test List")
        all.tap()
        XCTAssertTrue(list.waitForExistence(timeout: 10), "All filter should show CI Test List")
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(shared.waitForNonExistence(timeout: 10))
    }

    /// Attaches a profile lists screenshot that survives passing runs.
    private func attachProfileListsScreenshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

extension locUITests {
    /// Records the map's top-right button: the Fresh finds sparkles (before) or "Places here" (after).
    /// INVIEW_PHASE=before taps the sparkles button; otherwise it opens the Places in View sheet,
    /// reopens it after moving the map, and checks the sparkles button is gone.
    func testMapInViewPlacesButton() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let email = env["TEST_ACCOUNT_EMAIL"], !email.isEmpty,
              let password = env["TEST_ACCOUNT_PASSWORD"], !password.isEmpty else {
            throw XCTSkip("TEST_ACCOUNT_EMAIL / TEST_ACCOUNT_PASSWORD not set")
        }
        let before = env["INVIEW_PHASE"] == "before"
        let app = XCUIApplication()
        app.launchEnvironment["UITEST_EMAIL"] = email
        app.launchEnvironment["UITEST_PASSWORD"] = password
        app.launch()
        defer { app.terminate() }

        let mapSearch = app.descendants(matching: .any).matching(identifier: A11yID.Search.mapBar).firstMatch
        let deadline = Date().addingTimeInterval(60)
        while Date() < deadline {
            if mapSearch.exists && mapSearch.isHittable { break }
            for id in ["onboarding.suggested.done", "onboarding.contacts.decline", "import.photos.tooltip.dismiss", "import.cancel"] {
                let button = app.descendants(matching: .any).matching(identifier: id).firstMatch
                if button.exists && button.isHittable { button.tap() }
            }
            for label in ["Not Now", "Skip", "Later", "Done", "Maybe Later"] {
                let button = app.buttons[label]
                if button.exists && button.isHittable { button.tap() }
            }
            let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow While Using App"]
            if allow.exists { allow.tap() }
            sleep(2)
        }
        guard mapSearch.waitForExistence(timeout: 10) else {
            attachInViewScreenshot(app, "inview-failure-map")
            XCTFail("Map search bar did not appear")
            return
        }
        sleep(6) // let pins load

        if before {
            let sparkles = app.descendants(matching: .any).matching(identifier: "map.freshFinds").firstMatch
            XCTAssertTrue(sparkles.waitForExistence(timeout: 10), "Fresh finds sparkles button missing")
            attachInViewScreenshot(app, "inview-before-01-map")
            sparkles.tap()
            let title = app.staticTexts["Fresh finds"].firstMatch
            _ = title.waitForExistence(timeout: 15)
            sleep(3)
            attachInViewScreenshot(app, "inview-before-02-sparkles-fresh-finds")
            return
        }

        let placesHere = app.descendants(matching: .any).matching(identifier: "map.placesHere").firstMatch
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "map.freshFinds").firstMatch.exists,
                       "Sparkles button should be gone from the map")
        guard placesHere.waitForExistence(timeout: 10) else {
            attachInViewScreenshot(app, "inview-failure-no-button")
            XCTFail("Places here button missing from the map top bar")
            return
        }
        XCTAssertTrue(placesHere.isHittable, "Places here button should be tappable")
        attachInViewScreenshot(app, "inview-after-01-map")

        placesHere.tap()
        let sheetTitle = app.staticTexts["Places in View"].firstMatch
        XCTAssertTrue(sheetTitle.waitForExistence(timeout: 15), "Places in View sheet did not open")
        sleep(5)
        attachInViewScreenshot(app, "inview-after-02-sheet")

        // Dismiss by swiping the sheet down.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        if !sheetTitle.waitForNonExistence(timeout: 5) {
            app.swipeDown(velocity: .fast)
            _ = sheetTitle.waitForNonExistence(timeout: 5)
        }
        XCTAssertTrue(placesHere.waitForExistence(timeout: 10), "Map controls did not return after closing the sheet")
        sleep(1)
        attachInViewScreenshot(app, "inview-after-03-closed")

        // Move the map, then reopen: the sheet lists the places in the new view.
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.55))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.40))
        from.press(forDuration: 0.1, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.3)
        sleep(5)
        attachInViewScreenshot(app, "inview-after-04-map-moved")
        placesHere.tap()
        XCTAssertTrue(sheetTitle.waitForExistence(timeout: 15), "Places in View sheet did not reopen")
        sleep(5)
        attachInViewScreenshot(app, "inview-after-05-sheet-after-move")
    }

    /// Attaches an in-view places flow screenshot that survives passing runs.
    private func attachInViewScreenshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
