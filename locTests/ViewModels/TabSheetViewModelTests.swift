//
//  TabSheetViewModelTests.swift
//  locTests
//
//  The tab sheet opens Explore at its root height (about 60% of the screen), other tabs at large; a lowered sheet
//  returns to where it was; a drag settles on the nearest of medium, root and large, or dismisses.
//

import XCTest
@testable import loc

@MainActor
final class TabSheetViewModelTests: XCTestCase {

    private let container: CGFloat = 800

    /// Explore opens at the root detent, which sits between medium and large.
    func testExploreOpensAtRootBetweenMediumAndLarge() {
        let sheet = TabSheetViewModel()

        sheet.present(for: .explore)

        XCTAssertEqual(sheet.detent, .root)
        XCTAssertGreaterThan(TabSheetDetent.root.fraction, TabSheetDetent.medium.fraction)
        XCTAssertLessThan(TabSheetDetent.root.fraction, TabSheetDetent.large.fraction)
    }

    /// Trips still opens at large.
    func testTripsOpensAtLarge() {
        let sheet = TabSheetViewModel()
        sheet.present(for: .explore)

        sheet.present(for: .trips)

        XCTAssertEqual(sheet.detent, .large)
    }

    /// Lowering from the root and restoring returns to the root, not to large.
    func testLowerAndRestoreReturnsToRoot() {
        let sheet = TabSheetViewModel()
        sheet.present(for: .explore)

        sheet.lowerToMedium()
        XCTAssertEqual(sheet.detent, .medium)

        sheet.restoreFromLowered()
        XCTAssertEqual(sheet.detent, .root)
    }

    /// Dragging up from the root settles on large; a small drag stays on the root.
    func testDragUpFromRootSettlesOnLargeAndSmallDragStays() {
        let sheet = TabSheetViewModel()
        sheet.present(for: .explore)

        _ = sheet.settle(afterDragTranslation: -20, predictedTranslation: -20, containerHeight: container)
        XCTAssertEqual(sheet.detent, .root)

        _ = sheet.settle(afterDragTranslation: -300, predictedTranslation: -300, containerHeight: container)
        XCTAssertEqual(sheet.detent, .large)
    }

    /// Dragging down from the root settles on medium, and a long drag dismisses.
    func testDragDownFromRootSettlesOnMediumThenDismisses() {
        let sheet = TabSheetViewModel()
        sheet.present(for: .explore)

        let dismissed = sheet.settle(afterDragTranslation: 150, predictedTranslation: 150, containerHeight: container)
        XCTAssertFalse(dismissed)
        XCTAssertEqual(sheet.detent, .medium)

        XCTAssertTrue(sheet.settle(afterDragTranslation: 300, predictedTranslation: 300, containerHeight: container))
    }

    /// A dragged height is kept when a lowered page is later popped.
    func testDraggedHeightIsNotRestoredOver() {
        let sheet = TabSheetViewModel()
        sheet.present(for: .explore)
        sheet.lowerToMedium()

        _ = sheet.settle(afterDragTranslation: -400, predictedTranslation: -400, containerHeight: container)
        sheet.restoreFromLowered()

        XCTAssertEqual(sheet.detent, .large)
    }

    /// A live header drag updates the translation, then finishDrag clears it and settles.
    func testFinishDragClearsTranslationAndSettles() {
        let sheet = TabSheetViewModel()
        sheet.present(for: .explore)

        sheet.setDragTranslation(-120)
        XCTAssertEqual(sheet.dragTranslation, -120)

        let dismissed = sheet.finishDrag(translation: -300, predictedTranslation: -300, containerHeight: container)
        XCTAssertFalse(dismissed)
        XCTAssertEqual(sheet.dragTranslation, 0)
        XCTAssertEqual(sheet.detent, .large)
    }
}
