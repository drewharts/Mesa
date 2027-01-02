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
        let tappedRealPin = try tapAnotherVisibleAnnotation()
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
    private func tapAnotherVisibleAnnotation() throws -> Bool {
        let hooks: Set<String> = [
            A11yID.UITest.presentPlaceDetail,
            A11yID.UITest.presentSecondPlaceDetail,
            A11yID.Place.title,
            A11yID.Place.header,
            A11yID.Place.detail,
            "map.placesHere"
        ]
        // XCTest rejects isHittable in query predicates. Filter a snapshot first,
        // then check the XCUIElement property on the remaining candidates.
        let root = try app.snapshot()
        var pending = [root]
        var inspected = 0
        while let node = pending.popLast(), inspected < 40 {
            pending.append(contentsOf: node.children.reversed())
            if hooks.contains(node.identifier) { continue }
            if node.label == "Wenwen" || node.label == "Present place detail" || node.label == "Present second place detail" { continue }
            let frame = node.frame
            guard frame.minY > 80, frame.maxY < root.frame.height * 0.65,
                  frame.width > 0, frame.height > 0, frame.width < 80, frame.height < 80 else { continue }
            inspected += 1
            let predicate = NSPredicate(format: "identifier == %@ AND label == %@", node.identifier, node.label)
            let el = app.descendants(matching: node.elementType).matching(predicate).firstMatch
            guard el.exists, el.frame == frame, el.isHittable else { continue }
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

    static func frameDirectory() -> URL? {
        let env = ProcessInfo.processInfo.environment
        guard let raw = env["PIN_ANIM_FRAME_DIR"], !raw.isEmpty else { return nil }
        let url = URL(fileURLWithPath: raw, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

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
        let outDir = FrameRecorder.frameDirectory()
        var written = 0
        for (i, frame) in captured.enumerated() {
            let name = String(format: "%@-t%06.3fs-%03d", prefix, frame.offset, i)
            let attachment = XCTAttachment(screenshot: frame.image)
            attachment.name = name
            attachment.lifetime = .keepAlways
            test.add(attachment)
            if let outDir {
                let url = outDir.appendingPathComponent("\(name).png")
                do {
                    try frame.image.pngRepresentation.write(to: url)
                    written += 1
                } catch {
                    // Keep going; attachments are the fallback.
                }
            }
        }
        let summaryText = "\(prefix): \(captured.count) frames, wrote \(written) pngs to \(outDir?.path ?? "nil"), last t=\(captured.last?.offset ?? 0)"
        let summary = XCTAttachment(string: summaryText)
        summary.name = "\(prefix)-summary"
        summary.lifetime = .keepAlways
        test.add(summary)
        if let outDir {
            let url = outDir.appendingPathComponent("\(prefix)-summary.txt")
            try? summaryText.write(to: url, atomically: true, encoding: .utf8)
        }
    }
}

private extension Thread {
    func join() {
        while !isFinished {
            Thread.sleep(forTimeInterval: 0.01)
        }
    }
}
