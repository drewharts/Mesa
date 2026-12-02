//
//  ExploreNavigationTonightTests.swift
//  locTests
//
//  Tonight swaps into the Explore sheet's own stack; a place opened from it lowers the sheet so the map shows
//  the pin, and leaving the place (pop, or switching tab) puts the sheet back.
//

import XCTest
@testable import loc

@MainActor
final class ExploreNavigationTonightTests: XCTestCase {

    private func makeNavigation() -> (ExploreNavigationViewModel, TabSheetViewModel, MapDisplayCoordinatorViewModel) {
        let navigation = ExploreNavigationViewModel()
        let tabSheet = TabSheetViewModel()
        let coordinator = MapDisplayCoordinatorViewModel()
        navigation.bind(mapCoordinator: coordinator, tabSheet: tabSheet)
        return (navigation, tabSheet, coordinator)
    }

    /// Tapping the Tonight card pushes Tonight onto the Explore stack instead of presenting a sheet.
    func testOpenTonightPushesOntoTheExploreStack() {
        let (navigation, _, _) = makeNavigation()

        navigation.openTonight()

        XCTAssertEqual(navigation.path, [.tonight])
    }

    /// Only a place sitting directly on top of Tonight counts as "opened from Tonight".
    func testPlaceOpenedFromTonightIsDetectedOnlyDirectlyAboveTonight() {
        XCTAssertTrue(ExploreNavigationViewModel.isPlaceOpenedFromTonight([.tonight, .place("a")]))
        XCTAssertTrue(ExploreNavigationViewModel.isPlaceOpenedFromTonight([.city(city), .tonight, .place("a")]))
        XCTAssertFalse(ExploreNavigationViewModel.isPlaceOpenedFromTonight([]))
        XCTAssertFalse(ExploreNavigationViewModel.isPlaceOpenedFromTonight([.tonight]))
        XCTAssertFalse(ExploreNavigationViewModel.isPlaceOpenedFromTonight([.place("a")]))
        XCTAssertFalse(ExploreNavigationViewModel.isPlaceOpenedFromTonight([.tonight, .place("a"), .place("b")]))
    }

    /// A place opened from Tonight lowers the sheet to medium; popping back to Tonight restores it.
    func testPlaceFromTonightLowersTheSheetAndPopRestoresIt() {
        let (navigation, tabSheet, _) = makeNavigation()
        navigation.openTonight()
        navigation.syncMapWithPath()
        XCTAssertEqual(tabSheet.detent, .large)

        navigation.openPlace("place-1")
        navigation.syncMapWithPath()
        XCTAssertEqual(tabSheet.detent, .medium)

        navigation.pop()
        navigation.syncMapWithPath()
        XCTAssertEqual(tabSheet.detent, .large)
    }

    /// Leaving the Explore tab while a Tonight place is open restores the sheet; coming back lowers it again.
    func testSwitchingTabsRestoresAndReturningLowersAgain() {
        let (navigation, tabSheet, _) = makeNavigation()
        navigation.openTonight()
        navigation.openPlace("place-1")
        navigation.syncMapWithPath()
        XCTAssertEqual(tabSheet.detent, .medium)

        navigation.setActive(false)
        XCTAssertEqual(tabSheet.detent, .large)

        navigation.setActive(true)
        XCTAssertEqual(tabSheet.detent, .medium)
    }

    /// A place opened from anywhere else does not touch the sheet height.
    func testPlaceNotFromTonightLeavesTheSheetAlone() {
        let (navigation, tabSheet, _) = makeNavigation()

        navigation.openPlace("place-1")
        navigation.syncMapWithPath()

        XCTAssertEqual(tabSheet.detent, .large)
    }

    private var city: ExploreCity {
        ExploreCity(key: "nyc", name: "New York", rawNames: ["New York"], listCount: 1)
    }
}
