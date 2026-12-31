//
//  MesaVoiceReviewTests.swift
//  locUITests
//
//  Hold-to-record voice review on the place page: hold, release, confirmation, Accept.
//  The microphone is stubbed with UITEST_VOICE_REVIEW_TRANSCRIPT (DEBUG only), which also
//  skips the network save so the test never writes a review.
//

import XCTest

final class MesaVoiceReviewTests: XCTestCase {
    private var app = XCUIApplication()
    private let timeout: TimeInterval = 30
    private let transcript = "The pasta was incredible and the room was lively, I would definitely come back"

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
        app.launchEnvironment["UITEST_VOICE_REVIEW_TRANSCRIPT"] = transcript
        app.launch()
    }

    func testHoldReleaseConfirmAccept() throws {
        let button = openPlaceAndFindReviewButton()
        attach("voice-01-place-write-a-review")

        // Screenshot while the finger is still down, to capture the recording state.
        DispatchQueue.global().asyncAfter(deadline: .now() + 1.2) { [app] in
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = "voice-02-holding-recording"
            attachment.lifetime = .keepAlways
            self.add(attachment)
        }
        button.press(forDuration: 2.4)
        attach("voice-03-release-transcribing")
        let transcribing = app.staticTexts["Transcribing..."]
        if !transcribing.exists {
            attach("voice-03b-transcribing-missed")
        }

        let confirmation = app.descendants(matching: .any).matching(identifier: "voiceReview.confirmation").firstMatch
        XCTAssertTrue(confirmation.waitForExistence(timeout: 10), "Confirmation should appear after releasing the hold")
        var confirmSwipes = 0
        while confirmation.exists && !onScreen(confirmation) && confirmSwipes < 4 {
            app.swipeUp()
            confirmSwipes += 1
            Thread.sleep(forTimeInterval: 0.5)
        }
        attach("voice-04-confirmation-accept")

        let draft = app.descendants(matching: .any).matching(identifier: "voiceReview.draft").firstMatch
        let shown = (draft.value as? String) ?? draft.label
        XCTAssertTrue(shown.contains("The pasta was incredible"), "Confirmation should show the transcript, got: \(shown)")
        XCTAssertTrue(app.staticTexts["Would go back"].exists, "Explicit 'come back' should infer would-go-back")

        let accept = app.buttons["voiceReview.accept"]
        XCTAssertTrue(accept.waitForExistence(timeout: 5), "Accept button missing")
        accept.tap()

        let posted = app.descendants(matching: .any).matching(identifier: "voiceReview.posted").firstMatch
        XCTAssertTrue(posted.waitForExistence(timeout: 10), "Review posted confirmation should appear after Accept")

        // The posted review is added to the place's reviews, which sit below the button.
        let review = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "The pasta was incredible")).firstMatch
        _ = review.waitForExistence(timeout: 5)
        var swipes = 0
        while !(review.exists && review.isHittable) && swipes < 4 {
            app.swipeUp()
            swipes += 1
            Thread.sleep(forTimeInterval: 0.5)
        }
        attach("voice-05-posted-review-on-place")
        XCTAssertTrue(review.exists, "Posted voice review should show in the place's reviews")
    }

    func testPlainTapOpensWrittenReview() throws {
        let button = openPlaceAndFindReviewButton()
        button.tap()
        let cancel = app.buttons["post.create.cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 10), "A plain tap should open the written review composer")
        attach("voice-06-plain-tap-composer")
    }

    private func openPlaceAndFindReviewButton() -> XCUIElement {
        let trigger = app.buttons[A11yID.UITest.presentPlaceDetail]
        XCTAssertTrue(trigger.waitForExistence(timeout: timeout), "UI test place-detail trigger did not appear")
        trigger.tap()

        // Expand the sheet from the peek so the Write a Review button is on screen.
        let header = app.descendants(matching: .any).matching(identifier: A11yID.Place.header).firstMatch
        _ = header.waitForExistence(timeout: timeout)
        let handle = header.exists ? header : placeTitle()
        handle.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.3))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)))
        Thread.sleep(forTimeInterval: 0.8)

        let button = app.descendants(matching: .any).matching(identifier: "place.detail.writeReview").firstMatch
        var swipes = 0
        while !onScreen(button) && swipes < 8 {
            app.swipeUp()
            swipes += 1
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTAssertTrue(onScreen(button), "Write a Review button not on screen")
        return button
    }

    private func placeTitle() -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: A11yID.Place.title).firstMatch
    }

    /// Exists, hittable, and fully inside the screen (elements below the fold can still report hittable).
    private func onScreen(_ element: XCUIElement) -> Bool {
        guard element.exists, element.isHittable else { return false }
        let f = element.frame
        return f.minY > 0 && f.maxY < app.frame.height - 20 && f.height > 0
    }

    private func attach(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
