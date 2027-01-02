//
//  VoiceReviewDraftTests.swift
//  locTests
//
//  Transcript-to-review mapping and would-return inference for hold-to-record voice reviews.
//

import XCTest
@testable import loc

final class VoiceReviewDraftTests: XCTestCase {

    func testReviewTextCleansWhitespaceCapitalizesAndPunctuates() {
        XCTAssertEqual(
            VoiceReviewDraft.reviewText(from: "  the pasta   was great\nand the service was kind "),
            "The pasta was great and the service was kind."
        )
    }

    func testReviewTextKeepsExistingEndPunctuation() {
        XCTAssertEqual(VoiceReviewDraft.reviewText(from: "loved it!"), "Loved it!")
    }

    func testReviewTextKeepsSpokenLanguage() {
        XCTAssertEqual(VoiceReviewDraft.reviewText(from: "la comida estaba deliciosa"), "La comida estaba deliciosa.")
    }

    func testReviewTextKeepsOtherLanguagesPunctuation() {
        XCTAssertEqual(VoiceReviewDraft.reviewText(from: "とても美味しかった。"), "とても美味しかった。")
        XCTAssertEqual(VoiceReviewDraft.reviewText(from: "很好吃"), "很好吃。")
    }

    func testEmptyTranscriptIsTooShort() {
        XCTAssertTrue(VoiceReviewDraft.isTooShort(duration: 3, transcript: "   "))
    }

    func testBriefPressIsTooShort() {
        XCTAssertTrue(VoiceReviewDraft.isTooShort(duration: 0.3, transcript: "great"))
    }

    func testNormalRecordingIsNotTooShort() {
        XCTAssertFalse(VoiceReviewDraft.isTooShort(duration: 2.5, transcript: "great tacos"))
    }

    func testPositiveWouldReturn() {
        XCTAssertEqual(VoiceReviewDraft.inferredWouldReturn(from: "Amazing ramen, I would definitely come back."), true)
        XCTAssertEqual(VoiceReviewDraft.inferredWouldReturn(from: "We'll be back soon"), true)
    }

    func testNegativeWouldReturn() {
        XCTAssertEqual(VoiceReviewDraft.inferredWouldReturn(from: "Slow service, I wouldn't come back."), false)
        XCTAssertEqual(VoiceReviewDraft.inferredWouldReturn(from: "I would not go back there"), false)
        XCTAssertEqual(VoiceReviewDraft.inferredWouldReturn(from: "Never going back"), false)
    }

    func testNegatedPositiveIsNotPositive() {
        XCTAssertNotEqual(VoiceReviewDraft.inferredWouldReturn(from: "I'm not coming back"), true)
    }

    func testNoExplicitSignalIsNil() {
        XCTAssertNil(VoiceReviewDraft.inferredWouldReturn(from: "The pasta was great and the room was loud."))
    }

    func testContractionExpansion() {
        XCTAssertEqual(VoiceReviewDraft.tokens("We'll be back"), ["we", "will", "be", "back"])
    }

    func testConflictingSignalsAreNil() {
        XCTAssertNil(VoiceReviewDraft.inferredWouldReturn(from: "I would come back for the pasta but my friend said she'd never go back"))
    }
}
