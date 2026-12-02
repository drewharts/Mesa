//
//  PlaceDetailShotTests.swift
//  locUITests
//
//  Verification screenshots for the sheet open height and list sheet header (temporary harness on feature/pdc-shots-sheet*).
//  Driven by .github/workflows/screenshots.yml. Read-only.
//

import XCTest

final class PlaceDetailShotTests: XCTestCase {
    private let genkiId = "62880881-793E-4D42-8094-F9E1C7EFD353"
    private let storeId = "65B0E6C7-6D88-4DA8-8D17-4A9CF402867A"
    private let guesthouseId = "6FF10E7A-60E2-4D77-B7A8-7BBAC6F8D2FC"
    private let dcListId = "6B53DF3B-779B-570F-AC86-2562F43E08BE"
    private let nycListId = "389894C6-3EE7-49D1-8D10-86DCAE238B7D"

    override func setUpWithError() throws {
        continueAfterFailure = true
        addUIInterruptionMonitor(withDescription: "System alerts") { alert in
            for label in ["Allow While Using App", "Allow", "OK", "Don\u{2019}t Allow", "Not Now"]
            where alert.buttons[label].exists {
                alert.buttons[label].tap()
                return true
            }
            return false
        }
    }

    func testGenkiMap() throws { try capture(prefix: "20_genki_map", scene: "place:\(genkiId):Genki Omakase") }
    func testGenkiExplore() throws { try capture(prefix: "21_genki_explore", scene: "exploreplace:\(genkiId)", isExplore: true) }
    func testListDC() throws { try captureList(prefix: "30_list_dc", listId: dcListId) }
    /// Large Dynamic Type makes the long list title wrap to two lines, like it does on a narrower phone.
    func testListDCLargeText() throws { try captureList(prefix: "40_list_dc_large", listId: dcListId, largeText: true) }
    func testListNYCLargeText() throws { try captureList(prefix: "41_list_nyc_large", listId: nycListId, largeText: true) }
    func testListNYC() throws { try captureList(prefix: "31_list_nyc", listId: nycListId) }

    /// Explore tab: open the first list card so the tab sheet lowers to its medium height.
    func testExploreList() throws {
        let app = launch(scene: "explore")
        waitForScene(in: app, kind: "explore")
        let lists = app.descendants(matching: .any).matching(identifier: "explore.list")
        _ = lists.firstMatch.waitForExistence(timeout: 60)
        for index in 0..<8 {
            let card = lists.element(boundBy: index)
            guard card.exists else { break }
            if !card.isHittable { app.swipeUp(); sleep(1) }
            card.tap()
            break
        }
        sleep(25)
        waitForImages(in: app)
        attach("32_explore_list", app: app)
        app.terminate()
    }

    // MARK: - Sheet height survey (temporary)

    func testExploreRoot() throws {
        let app = launch(scene: "explore")
        waitForScene(in: app, kind: "explore")
        sleep(20)
        waitForImages(in: app)
        attach("70_explore_root", app: app)
        app.terminate()
    }

    func testTonightInExplore() throws {
        let app = openTonight()
        sleep(30)
        waitForImages(in: app)
        attach("71_tonight", app: app)
        app.terminate()
    }

    func testTonightPlace() throws {
        let app = openTonight()
        sleep(30)
        let pick = app.descendants(matching: .any).matching(identifier: "tonight.pick").firstMatch
        if pick.waitForExistence(timeout: 60) { pick.tap() }
        let back = app.descendants(matching: .any).matching(identifier: "place.detail.back").firstMatch
        _ = back.waitForExistence(timeout: 60)
        sleep(25)
        waitForImages(in: app)
        attach("72_tonight_place", app: app)
        app.terminate()
    }

    private func openTonight() -> XCUIApplication {
        let app = launch(scene: "explore")
        waitForScene(in: app, kind: "explore")
        sleep(10)
        let cards = app.descendants(matching: .any).matching(identifier: "explore.shortcut")
        let tonight = cards.firstMatch
        _ = tonight.waitForExistence(timeout: 30)
        tonight.tap()
        return app
    }

    private func launch(scene: String, largeText: Bool = false) -> XCUIApplication {
        let env = ProcessInfo.processInfo.environment
        let app = XCUIApplication()
        app.launchArguments += ["-MesaScreenshotMode", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if largeText { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXL"] }
        app.launchEnvironment["MESA_SCREENSHOT_SCENE"] = scene
        app.launchEnvironment["MESA_DEMO_EMAIL"] = env["MESA_DEMO_EMAIL"] ?? ""
        app.launchEnvironment["MESA_DEMO_PASSWORD"] = env["MESA_DEMO_PASSWORD"] ?? ""
        app.launch()
        return app
    }

    /// Map list sheet at its initial height.
    private func captureList(prefix: String, listId: String, largeText: Bool = false) throws {
        let app = launch(scene: "list:\(listId)", largeText: largeText)
        waitForScene(in: app, kind: "list")
        let findTable = app.descendants(matching: .any).matching(identifier: "list.findTable").firstMatch
        _ = findTable.waitForExistence(timeout: 60)
        sleep(15)
        waitForImages(in: app)
        attach(prefix, app: app)
        app.terminate()
    }

    private func capture(prefix: String, scene: String, isExplore: Bool = false) throws {
        let env = ProcessInfo.processInfo.environment
        let app = XCUIApplication()
        app.launchArguments += ["-MesaScreenshotMode", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["MESA_SCREENSHOT_SCENE"] = scene
        app.launchEnvironment["MESA_DEMO_EMAIL"] = env["MESA_DEMO_EMAIL"] ?? ""
        app.launchEnvironment["MESA_DEMO_PASSWORD"] = env["MESA_DEMO_PASSWORD"] ?? ""
        app.launch()
        let kind = String(scene.split(separator: ":").first ?? "place")
        waitForScene(in: app, kind: kind)
        if isExplore { waitForExplorePlace(in: app) }
        // Insights priority photos and the Google photo fallback are not tracked
        // by the readiness probe; give them a long window after the sheet is open.
        sleep(isExplore ? 35 : 20)
        waitForPhotoRow(in: app, timeout: 45)
        waitForImages(in: app)
        attach("\(prefix)_top", app: app)
        app.terminate()
    }

    private func attach(_ name: String, app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
        let photos = hasPhotoRow(in: app) ? "photos=1" : "photos=0"
        let diag = XCTAttachment(string: "\(name) \(readiness(in: app) ?? "no probe");\(photos)")
        diag.name = "diag_\(name)"
        diag.lifetime = .keepAlways
        add(diag)
    }

    private func hasPhotoRow(in app: XCUIApplication) -> Bool {
        app.descendants(matching: .any).matching(identifier: "place.detail.photos").firstMatch.exists
    }

    /// Explore scene is marked ready when the tab opens, before the place is pushed.
    private func waitForExplorePlace(in app: XCUIApplication, timeout: TimeInterval = 150) {
        let back = app.descendants(matching: .any).matching(identifier: "place.detail.back").firstMatch
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if back.exists { return }
            sleep(2)
        }
    }

    private func waitForPhotoRow(in app: XCUIApplication, timeout: TimeInterval) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if hasPhotoRow(in: app) { return }
            sleep(2)
        }
    }

    private func readiness(in app: XCUIApplication) -> String? {
        let probe = app.descendants(matching: .any).matching(identifier: "screenshot.ready").firstMatch
        return probe.exists ? probe.value as? String : nil
    }

    private func isLoading(_ app: XCUIApplication) -> Bool {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH[c] 'Loading'")).count > 0
    }

    private func waitForScene(in app: XCUIApplication, kind: String = "place") {
        let deadline = Date().addingTimeInterval(150)
        var idle = 0
        while Date() < deadline {
            if let value = readiness(in: app) {
                let ready = value.contains("scene=\(kind)") && value.contains("shimmer=0") && value.contains("images=1")
                    && value.contains("pfp=1") && !isLoading(app)
                idle = ready ? idle + 1 : 0
                if idle >= 3 { return }
            }
            sleep(2)
        }
    }

    private func waitForImages(in app: XCUIApplication, timeout: TimeInterval = 90) {
        let deadline = Date().addingTimeInterval(timeout)
        var stable = 0
        while Date() < deadline {
            let ok = (readiness(in: app) ?? "").contains("images=1") && !isLoading(app)
            stable = ok ? stable + 1 : 0
            if stable >= 3 { return }
            sleep(1)
        }
    }
}
