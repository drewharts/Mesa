//
//  ExploreNavigationTonightTests.swift
//  locTests
//
//  Tonight swaps into the Explore sheet's own stack. Tonight and any place page on the stack rest the sheet at medium
//  so the map shows the pin; leaving them (pop, or switching tab) puts the sheet back at the Explore root height (about 60% of the screen).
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
        tabSheet.present(for: .explore)
        return (navigation, tabSheet, coordinator)
    }

    /// Tapping the Tonight card pushes Tonight onto the Explore stack instead of presenting a sheet.
    func testOpenTonightPushesOntoTheExploreStack() {
        let (navigation, _, _) = makeNavigation()

        navigation.openTonight()

        XCTAssertEqual(navigation.path, [.tonight])
    }

    /// Tonight or a place page on top of a path with no list counts; a list anywhere on the path leaves the height to its pins.
    func testNeedsLoweredSheetOnlyForTonightOrPlaceWithoutAList() {
        XCTAssertTrue(ExploreNavigationViewModel.needsLoweredSheet([.tonight]))
        XCTAssertTrue(ExploreNavigationViewModel.needsLoweredSheet([.tonight, .place("a")]))
        XCTAssertTrue(ExploreNavigationViewModel.needsLoweredSheet([.city(city), .tonight, .place("a")]))
        XCTAssertTrue(ExploreNavigationViewModel.needsLoweredSheet([.place("a")]))
        XCTAssertFalse(ExploreNavigationViewModel.needsLoweredSheet([]))
        XCTAssertFalse(ExploreNavigationViewModel.needsLoweredSheet([.city(city)]))
        XCTAssertFalse(ExploreNavigationViewModel.needsLoweredSheet([.list(list, startFindTable: false), .place("a")]))
    }

    /// Opening Tonight lowers the sheet to medium; going back to Explore restores it.
    func testTonightLowersTheSheetAndPopRestoresIt() {
        let (navigation, tabSheet, _) = makeNavigation()
        XCTAssertEqual(tabSheet.detent, .root)

        navigation.openTonight()
        navigation.syncMapWithPath()
        XCTAssertEqual(tabSheet.detent, .medium)

        navigation.pop()
        navigation.syncMapWithPath()
        XCTAssertEqual(tabSheet.detent, .root)
    }

    /// A place opened from Tonight keeps the sheet at medium; popping to Tonight keeps it, popping to Explore restores it.
    func testPlaceFromTonightStaysLowerUntilBackAtExplore() {
        let (navigation, tabSheet, _) = makeNavigation()
        navigation.openTonight()
        navigation.openPlace("place-1")
        navigation.syncMapWithPath()
        XCTAssertEqual(tabSheet.detent, .medium)

        navigation.pop()
        navigation.syncMapWithPath()
        XCTAssertEqual(tabSheet.detent, .medium)

        navigation.pop()
        navigation.syncMapWithPath()
        XCTAssertEqual(tabSheet.detent, .root)
    }

    /// A place opened straight from Explore lowers the sheet too, and popping it restores the height.
    func testPlaceFromExploreLowersTheSheetAndPopRestoresIt() {
        let (navigation, tabSheet, _) = makeNavigation()

        navigation.openPlace("place-1")
        navigation.syncMapWithPath()
        XCTAssertEqual(tabSheet.detent, .medium)

        navigation.pop()
        navigation.syncMapWithPath()
        XCTAssertEqual(tabSheet.detent, .root)
    }

    /// Leaving the Explore tab while a place is open restores the sheet; coming back lowers it again.
    func testSwitchingTabsRestoresAndReturningLowersAgain() {
        let (navigation, tabSheet, _) = makeNavigation()
        navigation.openTonight()
        navigation.openPlace("place-1")
        navigation.syncMapWithPath()
        XCTAssertEqual(tabSheet.detent, .medium)

        navigation.setActive(false)
        XCTAssertEqual(tabSheet.detent, .root)

        navigation.setActive(true)
        XCTAssertEqual(tabSheet.detent, .medium)
    }

    /// A user who dragged the sheet up while on a place keeps that height when the place is popped.
    func testUserDraggedHeightSurvivesPop() {
        let (navigation, tabSheet, _) = makeNavigation()
        navigation.openPlace("place-1")
        navigation.syncMapWithPath()
        XCTAssertEqual(tabSheet.detent, .medium)

        _ = tabSheet.settle(afterDragTranslation: -400, predictedTranslation: -400, containerHeight: 800)
        XCTAssertEqual(tabSheet.detent, .large)

        navigation.pop()
        navigation.syncMapWithPath()
        XCTAssertEqual(tabSheet.detent, .large)
    }

    private var list: ExploreList {
        ExploreList(
            id: "list-1", name: "List", city: nil, imageURL: nil, ownerId: "owner", placeCount: 3,
            createdAt: nil, updatedAt: nil, latitude: nil, longitude: nil
        )
    }

    private var city: ExploreCity {
        ExploreCity(key: "nyc", name: "New York", rawNames: ["New York"], listCount: 1)
    }
}
