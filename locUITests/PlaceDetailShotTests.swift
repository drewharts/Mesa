//
//  PlaceDetailShotTests.swift
//  locUITests
//
//  Verification screenshots for the reordered place detail sheet.
//  Driven by .github/workflows/screenshots.yml. Read-only.
//

import XCTest

final class PlaceDetailShotTests: XCTestCase {
    private let genkiId = "62880881-793E-4D42-8094-F9E1C7EFD353"
    private let storeId = "65B0E6C7-6D88-4DA8-8D17-4A9CF402867A"
    private let guesthouseId = "6FF10E7A-60E2-4D77-B7A8-7BBAC6F8D2FC"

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

    func testStore313Map() throws { try capture(prefix: "10_313_map", scene: "place:\(storeId):313 NEW YORK") }
    func testStore313Explore() throws { try capture(prefix: "11_313_explore", scene: "exploreplace:\(storeId)", isExplore: true) }
    func testGenkiMap() throws { try capture(prefix: "20_genki_map", scene: "place:\(genkiId):Genki Omakase") }
    func testGenkiExplore() throws { try capture(prefix: "21_genki_explore", scene: "exploreplace:\(genkiId)", isExplore: true) }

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
