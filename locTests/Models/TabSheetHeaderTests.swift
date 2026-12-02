//
//  TabSheetHeaderTests.swift
//  locTests
//
//  The Explore user-profile header must hide the sheet title so the name is not shown twice.
//

import XCTest
@testable import loc

final class TabSheetHeaderTests: XCTestCase {

    /// A profile header is grabber-only and does not repeat the person's name in the strip.
    func testUserProfileHeaderHidesStripAndDoesNotRepeatName() {
        let header = TabSheetHeader.userProfile(id: "abc") {}

        XCTAssertTrue(header.hidesStripContent)
        XCTAssertTrue(header.title.isEmpty)
        XCTAssertFalse(header.hasDetailLine)
        XCTAssertEqual(header.id, "user-abc")
        XCTAssertNil(header.creator)
        XCTAssertNil(header.detail)
        XCTAssertNil(header.onShare)
        XCTAssertNil(header.saveToggle)
    }

    /// List-style headers still show a title and detail line so existing sheets are unchanged.
    func testListHeaderStillShowsTitleAndDetail() {
        let header = TabSheetHeader(
            id: "list-1",
            title: "Hardest Tables in NYC",
            creator: TabSheetHeader.Creator(name: "Alanna", photoURL: nil, onTap: nil),
            detail: "75 places",
            onBack: {},
            onShare: {}
        )

        XCTAssertFalse(header.hidesStripContent)
        XCTAssertEqual(header.title, "Hardest Tables in NYC")
        XCTAssertTrue(header.hasDetailLine)
    }
}
