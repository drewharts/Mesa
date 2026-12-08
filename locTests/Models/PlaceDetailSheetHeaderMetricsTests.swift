//
//  PlaceDetailSheetHeaderMetricsTests.swift
//  locTests
//
//  The place-detail title row sits in a fixed header under the grabber so dragging
//  it resizes the sheet. The combined grabber-plus-title target must be comfortably
//  tall (about 60–70 pt).
//

import XCTest
@testable import loc

final class PlaceDetailSheetHeaderMetricsTests: XCTestCase {

    /// Grabber plus title row is a comfortable drag target: at least 60 pt, about 70 pt.
    func testGrabberPlusTitleRowIsAComfortableDragTarget() {
        let height = PlaceDetailSheetHeaderMetrics.minGrabberPlusRowHeight
        XCTAssertGreaterThanOrEqual(height, 60)
        XCTAssertEqual(height, 71, accuracy: 0.1)
        XCTAssertEqual(PlaceDetailSheetHeaderMetrics.typicalGrabberHeight, 22)
        XCTAssertEqual(
            PlaceDetailSheetHeaderMetrics.typicalGrabberHeight
                + PlaceDetailSheetHeaderMetrics.topPadding
                + PlaceDetailSheetHeaderMetrics.minTitleContentHeight
                + PlaceDetailSheetHeaderMetrics.bottomPadding,
            height
        )
    }

    /// The title row itself has room for a line of largeTitle and the trailing buttons.
    func testTitleRowFitsNameAndActions() {
        XCTAssertGreaterThanOrEqual(PlaceDetailSheetHeaderMetrics.minTitleContentHeight, 32)
        XCTAssertEqual(PlaceDetailSheetHeaderMetrics.minRowHeight, 37)
        XCTAssertEqual(PlaceDetailSheetHeaderMetrics.horizontalPadding, 24)
    }
}
