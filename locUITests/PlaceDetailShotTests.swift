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

    func testDC() throws { try captureList(prefix: "50_dc", listId: dcListId) }
    func testDCLarge() throws { try captureList(prefix: "51_dc_large", listId: dcListId, largeText: true) }
    func testNYC() throws { try captureList(prefix: "52_nyc", listId: nycListId) }
    func testNYCLarge() throws { try captureList(prefix: "53_nyc_large", listId: nycListId, largeText: true) }
    /// Forces the lookup to report "no reservable places" (harness-only flag) to see the header without the button.
    func testNYCNoButton() throws { try captureList(prefix: "54_nyc_nobutton", listId: nycListId, noButton: true, waitForButton: false) }
    func testDCNoButtonLarge() throws { try captureList(prefix: "55_dc_nobutton_large", listId: dcListId, largeText: true, noButton: true, waitForButton: false) }

    private func launch(scene: String, largeText: Bool = false, noButton: Bool = false) -> XCUIApplication {
        let env = ProcessInfo.processInfo.environment
        let app = XCUIApplication()
        app.launchArguments += ["-MesaScreenshotMode", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if noButton { app.launchArguments += ["-MesaNoFindTable"] }
        if largeText { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXL"] }
        app.launchEnvironment["MESA_SCREENSHOT_SCENE"] = scene
        app.launchEnvironment["MESA_DEMO_EMAIL"] = env["MESA_DEMO_EMAIL"] ?? ""
        app.launchEnvironment["MESA_DEMO_PASSWORD"] = env["MESA_DEMO_PASSWORD"] ?? ""
        app.launch()
        return app
    }

    /// Map list sheet at its initial height.
    private func captureList(prefix: String, listId: String, largeText: Bool = false, noButton: Bool = false, waitForButton: Bool = true) throws {
        let app = launch(scene: "list:\(listId)", largeText: largeText, noButton: noButton)
        waitForScene(in: app, kind: "list")
        let findTable = app.descendants(matching: .any).matching(identifier: "list.findTable").firstMatch
        _ = findTable.waitForExistence(timeout: waitForButton ? 60 : 10)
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
