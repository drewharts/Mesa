import XCTest
@testable import loc

final class PlaceMediaLayoutTests: XCTestCase {
    private let width: CGFloat = 390

    func testStripHeightByCount() {
        XCTAssertEqual(PlaceMediaLayout.stripHeight(forCount: 0), 0)
        XCTAssertEqual(PlaceMediaLayout.stripHeight(forCount: 1), 176)
        XCTAssertEqual(PlaceMediaLayout.stripHeight(forCount: 2), 150)
        XCTAssertEqual(PlaceMediaLayout.stripHeight(forCount: 3), 130)
        XCTAssertEqual(PlaceMediaLayout.stripHeight(forCount: 4), 112)
        XCTAssertEqual(PlaceMediaLayout.stripHeight(forCount: 30), 112)
    }

    func testSingleTileIsFullWidthHero() {
        let layout = PlaceMediaLayout.make(count: 1, containerWidth: width)
        XCTAssertFalse(layout.scrolls)
        XCTAssertEqual(layout.tileSize, CGSize(width: 358, height: 176))
        XCTAssertEqual(layout.cornerRadius, 12)
    }

    func testTwoAndThreeTilesFillTheWidthExactly() {
        for count in 2...3 {
            let layout = PlaceMediaLayout.make(count: count, containerWidth: width)
            let used = layout.tileSize.width * CGFloat(count) + PlaceMediaLayout.spacing * CGFloat(count - 1)
            XCTAssertFalse(layout.scrolls)
            XCTAssertEqual(used, width - 32, accuracy: 0.001)
            XCTAssertEqual(layout.videoWidth, layout.tileSize.width)
        }
    }

    func testFourOrMoreTilesScrollWithFixedTileSizes() {
        let layout = PlaceMediaLayout.make(count: 4, containerWidth: width)
        XCTAssertTrue(layout.scrolls)
        XCTAssertEqual(layout.tileSize, CGSize(width: 116, height: 112))
        XCTAssertEqual(layout.videoWidth, 84)
    }

    func testZeroWidthNeverGoesNegative() {
        XCTAssertEqual(PlaceMediaLayout.make(count: 2, containerWidth: 0).tileSize.width, 0)
    }
}
