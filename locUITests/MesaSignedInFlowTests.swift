//
//  MesaSignedInFlowTests.swift
//  locUITests
//
//  Signed-in, read-only flows against the dedicated CI test account. They XCTSkip unless
//  TEST_ACCOUNT_EMAIL / TEST_ACCOUNT_PASSWORD are in the environment (CI passes them as
//  TEST_RUNNER_TEST_ACCOUNT_EMAIL/PASSWORD from GitHub secrets). Sign-in is programmatic: the credentials are passed as
//  launch environment (UITEST_EMAIL / UITEST_PASSWORD) and the DEBUG-only LoginView hook signs in without typing. Never saves or deletes data.
//

import XCTest

final class MesaSignedInFlowTests: XCTestCase {
    private var app = XCUIApplication()
    private let timeout: TimeInterval = 30
    private let listName = "CI Test List"

    /// Skips unless credentials exist, then launches the app and signs in through the real UI.
    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let email = env["TEST_ACCOUNT_EMAIL"], !email.isEmpty,
              let password = env["TEST_ACCOUNT_PASSWORD"], !password.isEmpty else {
            throw XCTSkip("TEST_ACCOUNT_EMAIL / TEST_ACCOUNT_PASSWORD not set")
        }
        addSystemAlertMonitor()
        app = XCUIApplication()
        app.launchEnvironment["UITEST_EMAIL"] = email
        app.launchEnvironment["UITEST_PASSWORD"] = password
        if name.contains("testFindTableResultsFlow") {
            app.launchEnvironment["UITEST_TABLE_AVAILABILITY"] = "1"
        }
        app.launch()
        waitForMainUI()
    }

    /// Attaches a failure screenshot when a test fails.
    override func tearDownWithError() throws {
        if let failures = testRun?.failureCount, failures > 0 {
            attachScreenshot("failure-\(name.replacingOccurrences(of: " ", with: "_"))")
        }
    }

    /// Explore tab shows city or list cards.
    func testExploreLoads() throws {
        tap(A11yID.Tab.explore)
        let content = anyMatching(ids: [A11yID.Explore.city, A11yID.Explore.list, A11yID.Explore.featured])
        XCTAssertTrue(content.waitForExistence(timeout: timeout), "No explore.city/list/featured content appeared")
        let shortcuts = app.buttons.matching(identifier: "explore.shortcut")
        XCTAssertTrue(shortcuts.firstMatch.waitForExistence(timeout: timeout), "explore.shortcut cards missing")
        for _ in 0..<3 {
            let fresh = shortcuts.matching(NSPredicate(format: "label CONTAINS %@", "Fresh finds")).firstMatch
            let profile = app.descendants(matching: .any).matching(identifier: A11yID.Tab.profile).firstMatch
            if fresh.exists && fresh.isHittable && fresh.frame.maxY <= profile.frame.minY { break }
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
            start.press(forDuration: 0.1, thenDragTo: end)
        }
        attachScreenshot("explore-loaded")
        XCTAssertEqual(shortcuts.count, 2, "Expected Tonight and Fresh finds cards")
    }

    /// Opens "CI Test List" from the profile lists section and sees its places.
    func testOpenList() throws {
        try openCITestList()
        attachScreenshot("list-detail")
    }

    /// Opens the Find a table sheet from the list.
    func testFindTable() throws {
        try openCITestList()
        let find = app.descendants(matching: .any).matching(identifier: A11yID.List.findTable).firstMatch
        XCTAssertTrue(find.waitForExistence(timeout: timeout), "list.findTable button missing")
        find.tap()
        let search = app.descendants(matching: .any).matching(identifier: A11yID.List.findTableSearch).firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: timeout), "Find a table sheet did not appear")
        attachScreenshot("find-table-sheet")
        app.swipeDown(velocity: .fast)
    }

    /// Records the whole Find a table flow on a public list, with deterministic availability in Debug builds.
    func testFindTableResultsFlow() throws {
        tap(A11yID.Tab.explore)
        let card = element("explore.featured")
        XCTAssertTrue(card.waitForExistence(timeout: timeout), "Featured list missing in Explore")
        card.tap()
        let find = element(A11yID.List.findTable)
        XCTAssertTrue(find.waitForExistence(timeout: timeout), "list.findTable button missing")
        attachSystemScreenshot("fastfirst-01-list")
        find.tap()
        let search = element(A11yID.List.findTableSearch)
        XCTAssertTrue(search.waitForExistence(timeout: 10), "Find a table sheet did not appear")
        let tomorrow = app.buttons["Tomorrow"].firstMatch
        XCTAssertTrue(tomorrow.waitForExistence(timeout: 5), "Tomorrow preset missing")
        tomorrow.tap()
        attachSystemScreenshot("fastfirst-02-search-tomorrow")

        let started = Date()
        search.tap()
        let slots = app.buttons.matching(identifier: "list.tile.tableTime").firstMatch
        let checking = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "Checking tables")).firstMatch
        if checking.exists { attachSystemScreenshot("fastfirst-03-loading") }
        XCTAssertTrue(slots.waitForExistence(timeout: 15), "First table results did not appear")
        let elapsed = Date().timeIntervalSince(started)
        let progress = element("list.findTable.progress")
        XCTAssertTrue(checking.exists, "Search finished before a partial result could be shown")
        XCTAssertTrue(progress.exists, "Progress missing while first results are showing")
        attachSystemScreenshot(String(format: "fastfirst-04-first-results-%.1f-seconds", elapsed))

        XCTAssertTrue(checking.waitForNonExistence(timeout: 35), "Find a table search did not finish")
        let summary = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Checked ")).firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 5), "Completed search summary missing")
        XCTAssertTrue(slots.exists)
        XCTAssertFalse(progress.exists, "Progress still shown after completion")
        attachSystemScreenshot(String(format: "fastfirst-05-complete-%.1f-seconds", Date().timeIntervalSince(started)))

        let showAll = app.buttons["Show all"].firstMatch
        XCTAssertTrue(showAll.waitForExistence(timeout: 5), "Show all missing")
        showAll.tap()
        XCTAssertTrue(showAll.waitForNonExistence(timeout: 5))
        XCTAssertTrue(find.waitForExistence(timeout: 5), "Find a table missing after returning to the full list")
        attachSystemScreenshot("fastfirst-06-show-all")
    }

    /// A start-to-finish record of looking up tables from a list and from a place page.
    func testPlaceTablesAndQuickLookup() throws {
        try openCITestList()
        let quickPill = element("list.tile.tables")
        XCTAssertTrue(quickPill.waitForExistence(timeout: timeout), "list.tile.tables quick-action pill missing on Resy tile")
        attachSystemScreenshot("tables-after-01-list")

        quickPill.tap()
        let quickSheet = element("quickTables.sheet")
        XCTAssertTrue(quickSheet.waitForExistence(timeout: timeout), "Quick tables sheet did not appear")
        let sheetTimes = element("place.times")
        XCTAssertTrue(sheetTimes.waitForExistence(timeout: timeout), "place.times did not appear in quick tables sheet")
        _ = element("place.times.loading").waitForNonExistence(timeout: timeout)
        attachSystemScreenshot("tables-after-03-quick-tables-sheet")

        chooseAvailableDay(menuScreenshot: "tables-after-04-quick-date-menu")
        attachSystemScreenshot("tables-after-05-quick-tables-available")

        let openPlace = element("quickTables.openPlace")
        XCTAssertTrue(openPlace.waitForExistence(timeout: 10), "quickTables.openPlace button missing")
        openPlace.tap()

        let title = element("place.detail.title")
        XCTAssertTrue(title.waitForExistence(timeout: timeout), "place detail sheet did not appear")
        sleep(2)
        attachSystemScreenshot("tables-after-06-open-place")

        expandPlaceDetail()
        attachSystemScreenshot("tables-after-07-expanded-place")

        let detailTimes = element("place.times")
        XCTAssertTrue(detailTimes.waitForExistence(timeout: timeout), "place.times section missing on place detail")
        scrollToTables(detailTimes)
        _ = element("place.times.loading").waitForNonExistence(timeout: timeout)
        attachSystemScreenshot("tables-after-08-place-tables-today")

        let party = element("place.times.party")
        XCTAssertTrue(party.exists, "Party size menu missing")
        party.tap()
        let two = app.buttons["2 people"].firstMatch
        XCTAssertTrue(two.waitForExistence(timeout: 10), "Party size options did not appear")
        attachSystemScreenshot("tables-after-09-place-party-menu")
        two.tap()

        chooseAvailableDay(menuScreenshot: "tables-after-10-place-date-menu")
        scrollToTables(detailTimes)
        attachSystemScreenshot("tables-after-11-place-seating-chips")

        let slot = app.buttons.matching(identifier: "place.times.slot").firstMatch
        XCTAssertTrue(slot.waitForExistence(timeout: timeout), "No available time chip on place page")
        if !slot.isHittable { scrollToTables(detailTimes) }
        slot.tap()

        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        let resy = XCUIApplication(bundleIdentifier: "com.resy.ResyApp")
        // Mesa can still report foreground while Safari is launching; look for the destination app directly.
        let destination = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            safari.state == .runningForeground || resy.state == .runningForeground
        }, object: nil)
        let result = XCTWaiter.wait(for: [destination], timeout: 30)
        if safari.state == .runningForeground {
            _ = safari.webViews.firstMatch.waitForExistence(timeout: 10)
        }
        attachSystemScreenshot("tables-after-12-tap-time-opens-resy")
        XCTAssertEqual(result, .completed, "Tapping a time did not open Safari or Resy for the booking page")
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func waitUntilHittable(_ target: XCUIElement, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if target.exists && target.isHittable { return true }
            sleep(1)
        }
        return target.exists && target.isHittable
    }

    /// Opens the day menu and picks a future day; OKONOMI has Resy times from Jan 5, 2027.
    private func chooseAvailableDay(menuScreenshot: String) {
        let days = element("place.times.date")
        XCTAssertTrue(days.waitForExistence(timeout: 10), "Day menu missing")
        days.tap()
        sleep(1)
        attachSystemScreenshot(menuScreenshot)

        let formatter = DateFormatter()
        formatter.calendar = Calendar.current
        formatter.locale = Locale.current
        formatter.setLocalizedDateFormatFromTemplate("EEEMMMd")

        // Use Wednesday a week out when possible; both Jan 6 and Jan 13 fall on Wednesday.
        var chosen: XCUIElement?
        for offset in 6...13 {
            guard let date = Calendar.current.date(byAdding: .day, value: offset, to: Date()) else { continue }
            let label = formatter.string(from: date)
            let option = app.buttons[label].firstMatch
            if option.exists {
                chosen = option
                if Calendar.current.component(.weekday, from: date) == 4 { break }
            }
        }
        XCTAssertNotNil(chosen, "No future day found in the day menu")
        chosen?.tap()
        sleep(2)
        _ = element("place.times.loading").waitForNonExistence(timeout: timeout)
    }

    private func expandPlaceDetail() {
        let header = element("place.detail.header")
        let handle = header.exists ? header : element("place.detail.title")
        let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.3))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.10))
        start.press(forDuration: 0.05, thenDragTo: end)
        sleep(1)
    }

    private func scrollToTables(_ target: XCUIElement) {
        for _ in 0..<5 {
            if target.exists && target.isHittable && target.frame.minY > 100 && target.frame.maxY < app.frame.height - 60 { return }
            let header = element("place.detail.header")
            if header.exists && header.frame.minY > app.frame.height * 0.25 {
                expandPlaceDetail()
                continue
            }
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.80))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.48))
            start.press(forDuration: 0.05, thenDragTo: end)
            sleep(1)
        }
    }

    /// Includes Safari or another app when a time chip hands off to Resy.
    private func attachSystemScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Profile page shows the test user's name.
    func testProfile() throws {
        tap(A11yID.Tab.profile)
        let name = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Mesa CI Test")).firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: timeout), "Profile name 'Mesa CI Test' not shown")
        attachScreenshot("profile")
    }

    /// The Google Maps import sheet opens from the "+" menu; cancelled without importing.
    func testImportSheetOpens() throws {
        tap(A11yID.Tab.profile)
        let add = app.descendants(matching: .any).matching(identifier: A11yID.Profile.addList).firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: timeout), "profile.lists.add missing")
        add.tap()
        let importButton = app.descendants(matching: .any).matching(identifier: A11yID.Import.googleMaps).firstMatch
        XCTAssertTrue(importButton.waitForExistence(timeout: timeout), "Import from Google Maps action missing")
        let url = app.descendants(matching: .any).matching(identifier: A11yID.Import.googleMapsURL).firstMatch
        for _ in 0..<3 where !url.exists {
            // Menu items can swallow a tap while the popover is still animating; retry until the sheet opens.
            _ = importButton.waitForExistence(timeout: 5)
            if importButton.exists { importButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
            _ = url.waitForExistence(timeout: 8)
        }
        XCTAssertTrue(url.exists, "import.googleMaps.url field missing")
        attachScreenshot("import-sheet")
        let submit = app.buttons["import.googleMaps.submit"]
        XCTAssertTrue(submit.exists, "import.googleMaps.submit missing")
        XCTAssertFalse(submit.isEnabled, "Empty import field should not enable extraction")
        let sample = "https://maps.app.goo.gl/example"
        url.tap()
        url.typeText(sample)
        XCTAssertEqual(url.value as? String, sample)
        XCTAssertTrue(submit.isEnabled, "Entered URL should enable extraction")
        attachScreenshot("import-sheet-entered")
        let cancel = app.descendants(matching: .any).matching(identifier: A11yID.Import.cancel).firstMatch
        if cancel.exists { cancel.tap() }
    }

    // MARK: - Helpers

    /// Dismisses system permission alerts (location, notifications, contacts, tracking) when they appear.
    private func addSystemAlertMonitor() {
        addUIInterruptionMonitor(withDescription: "System permission alerts") { alert in
            for label in ["Allow While Using App", "Allow", "OK", "Ask App Not to Track", "Don\u{2019}t Allow"]
            where alert.buttons[label].exists {
                alert.buttons[label].tap()
                return true
            }
            return false
        }
    }

    /// Waits for the tab bar, dismissing post-login popups that cover it.
    private func waitForMainUI() {
        let tab = app.descendants(matching: .any).matching(identifier: A11yID.Tab.profile).firstMatch
        let deadline = Date().addingTimeInterval(60)
        while Date() < deadline {
            if tab.exists && tab.isHittable { return }
            dismissPopups()
            sleep(2)
        }
        attachScreenshot("main-ui-not-reached")
        XCTFail("Main tab bar did not appear after sign-in")
    }

    /// Taps common post-login dismiss buttons if present; never fails when absent.
    private func dismissPopups() {
        let ids = ["onboarding.suggested.done", "onboarding.contacts.decline", "import.photos.tooltip.dismiss", "import.cancel"]
        for id in ids {
            let button = app.descendants(matching: .any).matching(identifier: id).firstMatch
            if button.exists && button.isHittable { button.tap() }
        }
        for label in ["Not Now", "Skip", "Later", "Done", "Close", "Maybe Later"] {
            let button = app.buttons[label]
            if button.exists && button.isHittable { button.tap() }
        }
    }

    /// Taps a tab bar item by identifier.
    private func tap(_ identifier: String) {
        let tab = app.descendants(matching: .any).matching(identifier: identifier).firstMatch
        XCTAssertTrue(tab.waitForExistence(timeout: timeout), "Tab \(identifier) not found")
        tab.tap()
    }

    /// Goes to Profile, taps the "CI Test List" card, and waits for its list detail on the map.
    private func openCITestList() throws {
        tap(A11yID.Tab.profile)
        let row = app.descendants(matching: .any)
            .matching(identifier: A11yID.Profile.listRow)
            .matching(NSPredicate(format: "label CONTAINS %@", listName)).firstMatch
        let byLabel = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", listName)).firstMatch
        let target = row.waitForExistence(timeout: timeout) ? row : byLabel
        XCTAssertTrue(target.waitForExistence(timeout: 10), "'\(listName)' not found in Profile lists")
        target.tap()
        let place = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "Okonomi")).firstMatch
        XCTAssertTrue(place.waitForExistence(timeout: timeout), "List detail with OKONOMI Brooklyn did not appear")
    }

    /// Returns a query matching any element whose identifier is in the given list.
    private func anyMatching(ids: [String]) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier IN %@", ids)).firstMatch
    }

    /// Attaches a screenshot that survives passing runs.
    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
