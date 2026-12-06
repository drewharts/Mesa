//
//  PlaceDetailSheetDetentTests.swift
//  locTests
//
//  The map-pin place detail sheet opens at a compact peek (~29% of the screen) and stays
//  there while content loads. The user can drag it to large. Loading must not jump it to
//  the old 800 pt max (~0.92) or a content-fitted mid height.
//

import SwiftUI
import XCTest
@testable import loc

final class PlaceDetailSheetDetentTests: XCTestCase {

    /// The default pin detent is the compact peek, well below the list/Explore medium and far below full screen.
    func testPinDetentIsTheCompactPeek() {
        XCTAssertEqual(PlaceDetailSheetDetent.default, .pin)
        XCTAssertEqual(PlaceDetailSheetDetent.pin.screenFraction, SheetHeights.placeFromPinFraction)
        XCTAssertEqual(SheetHeights.placeFromPinFraction, 0.29, accuracy: 0.0001)
        XCTAssertLessThan(PlaceDetailSheetDetent.pin.screenFraction, SheetHeights.mediumFraction)
        XCTAssertLessThan(PlaceDetailSheetDetent.pin.screenFraction, 0.75)
        XCTAssertEqual(PlaceDetailSheetDetent.pin.presentationDetent, .fraction(0.29))
    }

    /// Large is the only expanded height; it is not selected automatically.
    func testLargeIsTheExpandedDetent() {
        XCTAssertEqual(PlaceDetailSheetDetent.large.screenFraction, 1)
        XCTAssertEqual(PlaceDetailSheetDetent.large.presentationDetent, .large)
        XCTAssertEqual(PlaceDetailSheetDetent.allPresentationDetents, [
            PlaceDetailSheetDetent.pin.presentationDetent,
            PlaceDetailSheetDetent.large.presentationDetent
        ])
    }

    /// Content finishing (or arriving in pieces) must leave the current detent alone.
    func testContentLoadDoesNotChangeDetent() {
        XCTAssertEqual(PlaceDetailSheetDetent.detentAfterContentLoad(current: .pin), .pin)
        XCTAssertEqual(PlaceDetailSheetDetent.detentAfterContentLoad(current: .large), .large)
    }

    /// Opening from a pin always starts at the pin peek, even if a previous session ended on large.
    func testPresentFromPinResetsToPin() {
        var detent = PlaceDetailSheetDetent.large
        detent = .default
        XCTAssertEqual(detent, .pin)
    }

    /// The advertised SwiftUI detents round-trip through the enum.
    func testPresentationDetentRoundTrip() {
        XCTAssertEqual(PlaceDetailSheetDetent(PlaceDetailSheetDetent.pin.presentationDetent), .pin)
        XCTAssertEqual(PlaceDetailSheetDetent(PlaceDetailSheetDetent.large.presentationDetent), .large)
        XCTAssertNil(PlaceDetailSheetDetent(.height(800)))
        XCTAssertNil(PlaceDetailSheetDetent(.height(250)))
        XCTAssertNil(PlaceDetailSheetDetent(.fraction(0.75)))
    }
}
