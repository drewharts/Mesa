import XCTest
@testable import loc

final class PlaceDetailSheetSizingTests: XCTestCase {
    private func sizing(content: CGFloat, strip: CGFloat = 112, base: CGFloat = 240) -> PlaceDetailSheetSizing {
        PlaceDetailSheetSizing.make(basePeek: base, metrics: PlaceDetailContentMetrics(contentHeight: content, stripHeight: strip))
    }

    func testUnmeasuredContentKeepsDefaultDetents() {
        let result = sizing(content: 0, strip: 0)
        XCTAssertEqual(result.peek, 240)
        XCTAssertEqual(result.large, 800)
    }

    func testShortContentCapsLargeAtContentPlusChrome() {
        XCTAssertEqual(sizing(content: 400).large, 456)
    }

    func testTallContentIsCappedAt800() {
        XCTAssertEqual(sizing(content: 2000).large, 800)
    }

    func testContentWithinToleranceOfPeekOffersOnlyPeek() {
        let result = sizing(content: 220)  // 276 wanted, 36 above the 240 peek
        XCTAssertNil(result.large)
        XCTAssertEqual(result.largestHeight, 240)
    }

    func testLargeIsAtLeastMinimumGrowthAbovePeek() {
        XCTAssertEqual(sizing(content: 235).large, 300)  // 291 wanted, 51 above peek -> bumped to peek + 60
    }

    func testTallStripRaisesPeek() {
        XCTAssertEqual(sizing(content: 0, strip: 176).peek, 304)
        XCTAssertEqual(sizing(content: 0, strip: 112).peek, 240)
        XCTAssertEqual(sizing(content: 0, strip: 130).peek, 258)
    }

    func testLargeNeverBelowRaisedPeek() {
        let result = sizing(content: 300, strip: 176)
        XCTAssertEqual(result.peek, 304)
        XCTAssertEqual(result.large, 364)  // 356 wanted is only 52 above the peek, bumped to 364
    }
}
