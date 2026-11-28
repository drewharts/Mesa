import XCTest
@testable import loc

@MainActor
final class TabSheetViewModelTests: XCTestCase {
    func testPlaceContentHeightIgnoresNonPositiveValues() {
        let viewModel = TabSheetViewModel()
        viewModel.setPlaceContentHeight(412.4)
        XCTAssertEqual(viewModel.placeContentHeight, 412)
        viewModel.setPlaceContentHeight(0)
        XCTAssertNil(viewModel.placeContentHeight)
        viewModel.setPlaceContentHeight(nil)
        XCTAssertNil(viewModel.placeContentHeight)
    }

    func testSettleWithCapBelowMediumStaysAtLarge() {
        let viewModel = TabSheetViewModel()  // large by default
        let dismissed = viewModel.settle(afterDragTranslation: 20, predictedTranslation: 20, containerHeight: 800, heightCap: 300)
        XCTAssertFalse(dismissed)
        XCTAssertEqual(viewModel.detent, .large)
    }

    func testSettleWithCapDismissesOnLongDragDown() {
        let viewModel = TabSheetViewModel()
        let dismissed = viewModel.settle(afterDragTranslation: 250, predictedTranslation: 300, containerHeight: 800, heightCap: 300)
        XCTAssertTrue(dismissed)
    }

    func testSettleWithoutCapStillPicksMediumAfterBigDrag() {
        let viewModel = TabSheetViewModel()
        _ = viewModel.settle(afterDragTranslation: 400, predictedTranslation: 400, containerHeight: 800)
        XCTAssertEqual(viewModel.detent, .medium)
    }
}
