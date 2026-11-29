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

    func testStore313() throws { try capture(prefix: "10_313", scene: "place:\(storeId):313 NEW YORK") }
    func testGenki() throws { try capture(prefix: "20_genki", scene: "place:\(genkiId):Genki Omakase") }
    func testGuesthouse() throws { try capture(prefix: "30_guesthouse", scene: "place:\(guesthouseId):Guesthouse New York") }

    private func capture(prefix: String, scene: String) throws {
        let env = ProcessInfo.processInfo.environment
        let app = XCUIApplication()
        app.launchArguments += ["-MesaScreenshotMode", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["MESA_SCREENSHOT_SCENE"] = scene
        app.launchEnvironment["MESA_DEMO_EMAIL"] = env["MESA_DEMO_EMAIL"] ?? ""
        app.launchEnvironment["MESA_DEMO_PASSWORD"] = env["MESA_DEMO_PASSWORD"] ?? ""
        app.launch()
        waitForScene(in: app)
        sleep(8)
        waitForImages(in: app)
        attach("\(prefix)_1_top", app: app)

        let handle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.715))
        handle.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)))
        sleep(3)
        waitForImages(in: app)
        attach("\(prefix)_2_expanded", app: app)

        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.80))
        from.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)))
        sleep(3)
        waitForImages(in: app)
        attach("\(prefix)_3_scrolled", app: app)
        app.terminate()
    }

    private func attach(_ name: String, app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
        let diag = XCTAttachment(string: "\(name) \(readiness(in: app) ?? "no probe")")
        diag.name = "diag_\(name)"
        diag.lifetime = .keepAlways
        add(diag)
    }

    private func readiness(in app: XCUIApplication) -> String? {
        let probe = app.descendants(matching: .any).matching(identifier: "screenshot.ready").firstMatch
        return probe.exists ? probe.value as? String : nil
    }

    private func isLoading(_ app: XCUIApplication) -> Bool {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH[c] 'Loading'")).count > 0
    }

    private func waitForScene(in app: XCUIApplication) {
        let deadline = Date().addingTimeInterval(150)
        var idle = 0
        while Date() < deadline {
            if let value = readiness(in: app) {
                let ready = value.contains("scene=place") && value.contains("shimmer=0") && value.contains("images=1")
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
