//
//  MesaPinTapAnimationTests.swift
//  locUITests
//
//  Presents the map-tab place detail sheet with animations ON, then swaps to a
//  second place while the sheet is open. A background thread captures screen
//  frames during tap() (which waits for the app to idle) so the animation is
//  visible even when simctl recordVideo is pointed at the wrong simulator.
//  Skips unless the CI test account is set. Does not replace MesaPinTapSheetTests.
//

import XCTest

final class MesaPinTapAnimationTests: XCTestCase {
    private var app = XCUIApplication()
    private let timeout: TimeInterval = 45

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let email = env["TEST_ACCOUNT_EMAIL"], !email.isEmpty,
              let password = env["TEST_ACCOUNT_PASSWORD"], !password.isEmpty else {
            throw XCTSkip("TEST_ACCOUNT_EMAIL / TEST_ACCOUNT_PASSWORD not set")
        }
        app = XCUIApplication()
        app.launchEnvironment["UITEST_EMAIL"] = email
        app.launchEnvironment["UITEST_PASSWORD"] = password
        app.launchEnvironment["UITEST_PRESENT_PLACE_DETAIL"] = "1"
        app.launchEnvironment["UITEST_ENABLE_ANIMATIONS"] = "1"
        app.launch()
        let trigger = app.buttons[A11yID.UITest.presentPlaceDetail]
        XCTAssertTrue(trigger.waitForExistence(timeout: timeout), "UI test place-detail trigger did not appear (main UI not reached)")
    }

    func testPinTapAndSecondPinWithAnimationsOn() throws {
        let first = app.buttons[A11yID.UITest.presentPlaceDetail]
        let second = app.buttons[A11yID.UITest.presentSecondPlaceDetail]
        XCTAssertTrue(second.waitForExistence(timeout: timeout), "Second-place trigger did not appear")

        Thread.sleep(forTimeInterval: 0.8)

        let firstFrames = FrameRecorder()
        firstFrames.start()
        Thread.sleep(forTimeInterval: 0.15)
        first.tap()
        Thread.sleep(forTimeInterval: 0.4)
        firstFrames.stopAndAttach(to: self, prefix: "first-pin")

        let title = placeTitle()
        XCTAssertTrue(title.waitForExistence(timeout: timeout), "Place detail title did not appear after the first present")

        Thread.sleep(forTimeInterval: 0.4)

        let secondFrames = FrameRecorder()
        secondFrames.start()
        Thread.sleep(forTimeInterval: 0.15)
        let tappedRealPin = tapAnotherVisibleAnnotation()
        if !tappedRealPin {
            second.tap()
        }
        Thread.sleep(forTimeInterval: 0.4)
        secondFrames.stopAndAttach(to: self, prefix: tappedRealPin ? "second-annotation" : "second-hook")
    }

    private func placeTitle() -> XCUIElement {
        let identified = app.descendants(matching: .any).matching(identifier: A11yID.Place.title).firstMatch
        if identified.exists { return identified }
        let namedButton = app.buttons["Wenwen"]
        if namedButton.exists { return namedButton }
        return identified
    }

    /// Tries to tap a visible map annotation that is not the current title control or the test hooks.
    private func tapAnotherVisibleAnnotation() -> Bool {
        let hooks: Set<String> = [
            A11yID.UITest.presentPlaceDetail,
            A11yID.UITest.presentSecondPlaceDetail,
            A11yID.Place.title,
            A11yID.Place.header,
            A11yID.Place.detail,
            "map.placesHere"
        ]
        let candidates = app.descendants(matching: .any).matching(NSPredicate(format: "isHittable == 1"))
        let count = min(candidates.count, 40)
        for i in 0..<count {
            let el = candidates.element(boundBy: i)
            let id = el.identifier
            let label = el.label
            if hooks.contains(id) { continue }
            if label == "Wenwen" || label == "Present place detail" || label == "Present second place detail" { continue }
            let frame = el.frame
            guard frame.minY > 80, frame.maxY < app.frame.height * 0.65, frame.width < 80, frame.height < 80 else {
                continue
            }
            el.tap()
            return true
        }
        return false
    }
}

/// Captures XCUIScreen screenshots on a background thread so frames keep coming
/// while `tap()` waits for in-flight animations to idle.
private final class FrameRecorder {
    private let lock = NSLock()
    private var frames: [(offset: TimeInterval, image: XCUIScreenshot)] = []
    private var origin: TimeInterval = 0
    private var running = false
    private var thread: Thread?

    func start() {
        lock.lock()
        running = true
        frames.removeAll()
        origin = ProcessInfo.processInfo.systemUptime
        lock.unlock()
        let thread = Thread { [weak self] in
            guard let self else { return }
            while true {
                self.lock.lock()
                let keepGoing = self.running
                let origin = self.origin
                self.lock.unlock()
                if !keepGoing { break }
                let shot = XCUIScreen.main.screenshot()
                let t = ProcessInfo.processInfo.systemUptime - origin
                self.lock.lock()
                if self.running {
                    self.frames.append((t, shot))
                }
                self.lock.unlock()
                Thread.sleep(forTimeInterval: 1.0 / 30.0)
            }
        }
        thread.qualityOfService = .userInteractive
        self.thread = thread
        thread.start()
    }

    func stopAndAttach(to test: XCTestCase, prefix: String) {
        lock.lock()
        running = false
        lock.unlock()
        thread?.join()
        thread = nil
        lock.lock()
        let captured = frames
        frames.removeAll()
        lock.unlock()
        for (i, frame) in captured.enumerated() {
            let attachment = XCTAttachment(screenshot: frame.image)
            attachment.name = String(format: "%@-t%06.3fs-%03d", prefix, frame.offset, i)
            attachment.lifetime = .keepAlways
            test.add(attachment)
        }
        let summary = XCTAttachment(string: "\(prefix): \(captured.count) frames, last t=\(captured.last?.offset ?? 0)")
        summary.name = "\(prefix)-summary"
        summary.lifetime = .keepAlways
        test.add(summary)
    }
}

private extension Thread {
    func join() {
        while !isFinished {
            Thread.sleep(forTimeInterval: 0.01)
        }
    }
}
