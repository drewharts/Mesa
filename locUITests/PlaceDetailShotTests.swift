//
//  PlaceDetailShotTests.swift
//  locUITests
//
//  Verification screenshots for saved lists (temporary harness on feature/pdc-shots-savelists).
//  Saves go to an in-memory DEBUG service (ScreenshotListSaveService); nothing is written to production.
//

import XCTest

final class PlaceDetailShotTests: XCTestCase {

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

    func testSavedListFlow() throws {
        let env = ProcessInfo.processInfo.environment
        let app = XCUIApplication()
        app.launchArguments += ["-MesaScreenshotMode", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["MESA_SCREENSHOT_SCENE"] = "explore"
        app.launchEnvironment["MESA_DEMO_EMAIL"] = env["MESA_DEMO_EMAIL"] ?? ""
        app.launchEnvironment["MESA_DEMO_PASSWORD"] = env["MESA_DEMO_PASSWORD"] ?? ""
        app.launch()
        waitForScene(in: app, kind: "explore")

        // The demo account owns the featured list (no Save on your own list), so open other creators' lists until one offers Save.
        let save = element("list.save", in: app)
        var found = false
        var tried: [String] = []
        let cards = app.descendants(matching: .any).matching(identifier: "explore.list")
        _ = cards.firstMatch.waitForExistence(timeout: 60)
        for index in 0..<10 where !found {
            let card = cards.element(boundBy: index)
            guard card.exists else { break }
            if !card.isHittable { app.swipeUp(); sleep(1) }
            tried.append(card.label)
            card.tap()
            found = save.waitForExistence(timeout: 25)
            if !found {
                let back = app.buttons["Back"].firstMatch
                if back.exists { back.tap() }
                sleep(3)
            }
        }
        let triedNote = tried.joined(separator: "|")
        sleep(10)
        waitForImages(in: app)
        attach("01_list_save", app: app, note: "saveButton=\(found ? 1 : 0) tried=\(triedNote)")

        if found {
            save.tap()
            sleep(4)
        }
        attach("02_list_saved", app: app, note: "label=\(save.exists ? save.label : "none")")

        element("tab.profile", in: app).tap()
        sleep(10)
        let savedTile = element("profile.lists.savedFrom", in: app)
        var swipes = 0
        while !(savedTile.exists && savedTile.isHittable) && swipes < 25 {
            app.swipeUp()
            swipes += 1
            sleep(1)
        }
        sleep(5)
        waitForImages(in: app, timeout: 30)
        attach("03_profile_saved", app: app, note: "savedTile=\(savedTile.exists ? 1 : 0) swipes=\(swipes)")

        if savedTile.exists {
            savedTile.tap()
            sleep(12)
            waitForImages(in: app, timeout: 30)
            attach("04_saved_list_open", app: app, note: "bookmark=\(element("list.save", in: app).exists ? 1 : 0)")
        }
        app.terminate()
    }

    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func attach(_ name: String, app: XCUIApplication, note: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
        let diag = XCTAttachment(string: "\(name) \(readiness(in: app) ?? "no probe");\(note)")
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

    private func waitForScene(in app: XCUIApplication, kind: String) {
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
