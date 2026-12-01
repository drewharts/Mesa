//
//  PlaceDetailShotTests.swift
//  locUITests
//
//  Verification screenshots for the other-user profile header (temporary harness
//  on feature/pdc-shots-profilename). Read-only: signs in and views, writes nothing.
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

    func testExploreUserProfile() throws {
        let app = launch(scene: "exploreuser")
        waitForScene(in: app, kind: "explore")
        let back = element("profile.external.back", in: app)
        let name = element("profile.external.name", in: app)
        _ = back.waitForExistence(timeout: 90)
        _ = name.waitForExistence(timeout: 30)
        sleep(8)
        waitForImages(in: app)
        let nameLabel = name.exists ? name.label : "none"
        let follow = element("profile.external.follow", in: app)
        attach("01_explore_user", app: app, note: "back=\(back.exists ? 1 : 0) name=\(name.exists ? 1 : 0) label=\(nameLabel) follow=\(follow.exists ? 1 : 0)")
        app.terminate()
    }

    func testListCreatorProfile() throws {
        let app = launch(scene: "explore")
        waitForScene(in: app, kind: "explore")
        let lists = app.descendants(matching: .any).matching(identifier: "explore.list")
        _ = lists.firstMatch.waitForExistence(timeout: 60)
        var opened = false
        for index in 0..<8 where !opened {
            let card = lists.element(boundBy: index)
            guard card.exists else { break }
            if !card.isHittable { app.swipeUp(); sleep(1) }
            card.tap()
            let creator = element("list.creator", in: app)
            if creator.waitForExistence(timeout: 20) {
                sleep(4)
                attach("02_list_before_creator", app: app, note: "creator=1 label=\(creator.label)")
                creator.tap()
                opened = true
            } else {
                let back = app.buttons["Back"].firstMatch
                if back.exists { back.tap() }
                sleep(2)
            }
        }
        let back = element("profile.external.back", in: app)
        let name = element("profile.external.name", in: app)
        _ = back.waitForExistence(timeout: 40)
        sleep(8)
        waitForImages(in: app)
        attach("03_list_creator", app: app, note: "opened=\(opened ? 1 : 0) back=\(back.exists ? 1 : 0) name=\(name.exists ? 1 : 0) label=\(name.exists ? name.label : "none")")
        app.terminate()
    }

    func testOwnProfile() throws {
        let app = launch(scene: "profile")
        waitForScene(in: app, kind: "profile")
        sleep(8)
        waitForImages(in: app)
        let ownName = element("profile.name", in: app)
        let inlineBack = element("profile.external.back", in: app)
        attach("04_own_profile", app: app, note: "ownName=\(ownName.exists ? 1 : 0) label=\(ownName.exists ? ownName.label : "none") externalBack=\(inlineBack.exists ? 1 : 0)")
        app.terminate()
    }

    // MARK: - Helpers

    private func launch(scene: String) -> XCUIApplication {
        let env = ProcessInfo.processInfo.environment
        let app = XCUIApplication()
        app.launchArguments += ["-MesaScreenshotMode", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["MESA_SCREENSHOT_SCENE"] = scene
        app.launchEnvironment["MESA_DEMO_EMAIL"] = env["MESA_DEMO_EMAIL"] ?? ""
        app.launchEnvironment["MESA_DEMO_PASSWORD"] = env["MESA_DEMO_PASSWORD"] ?? ""
        app.launch()
        return app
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
                let ready = value.contains("scene=\(kind)") && value.contains("shimmer=0") && !isLoading(app)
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
