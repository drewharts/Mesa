//
//  ExploreProfileSheetTests.swift
//  locTests
//
//  A profile opened from Search lives in the Explore sheet. Tapping a list on it pushes that list
//  so the map shows its pins, instead of a full-page profile with a nested list sheet.
//

import XCTest
@testable import loc

@MainActor
final class ExploreProfileSheetTests: XCTestCase {

    private func makeNavigation() -> (ExploreNavigationViewModel, TabSheetViewModel, MapDisplayCoordinatorViewModel) {
        let navigation = ExploreNavigationViewModel()
        let tabSheet = TabSheetViewModel()
        let coordinator = MapDisplayCoordinatorViewModel()
        navigation.bind(mapCoordinator: coordinator, tabSheet: tabSheet)
        tabSheet.present(for: .explore)
        return (navigation, tabSheet, coordinator)
    }

    /// Search replaces the Explore path with just the profile so Back returns to Explore's root.
    func testShowProfileReplacesThePath() {
        let (navigation, _, _) = makeNavigation()
        navigation.openCity(city)
        navigation.showProfile(profile)

        XCTAssertEqual(navigation.path, [.user(profile)])
    }

    /// A profile in the sheet stays at the Explore root height so the lists are readable.
    func testProfileDoesNotLowerTheSheet() {
        let (navigation, tabSheet, coordinator) = makeNavigation()
        navigation.showProfile(profile)
        navigation.syncMapWithPath()

        XCTAssertFalse(ExploreNavigationViewModel.needsLoweredSheet(navigation.path))
        XCTAssertEqual(tabSheet.detent, .root)
        XCTAssertNil(coordinator.tabListPins)
    }

    /// Tapping a list on that profile pins the list on the map (the same path a list from Explore uses).
    func testOpeningAListFromAProfilePinsTheMap() {
        let (navigation, _, coordinator) = makeNavigation()
        navigation.showProfile(profile)
        navigation.syncMapWithPath()
        XCTAssertNil(coordinator.tabListPins)

        navigation.openList(list)
        navigation.syncMapWithPath()

        XCTAssertEqual(navigation.path, [.user(profile), .list(list, startFindTable: false)])
        XCTAssertEqual(coordinator.tabListPins?.listId, list.id)
        XCTAssertEqual(coordinator.tabListPins?.ownerId, list.ownerId)
    }

    /// Popping the list clears the pins and leaves the profile in the sheet.
    func testPoppingTheListClearsPinsAndKeepsTheProfile() {
        let (navigation, _, coordinator) = makeNavigation()
        navigation.showProfile(profile)
        navigation.openList(list)
        navigation.syncMapWithPath()
        XCTAssertNotNil(coordinator.tabListPins)

        navigation.pop()
        navigation.syncMapWithPath()

        XCTAssertEqual(navigation.path, [.user(profile)])
        XCTAssertNil(coordinator.tabListPins)
    }

    /// A profile list converts to an Explore list with the profile as owner when the list row has none.
    func testExploreListFromProfileListUsesProfileAsOwner() {
        let placeList = LightweightPlaceList(
            list_id: "abc",
            name: "Date spots",
            is_public: true,
            image: "https://example.com/c.jpg",
            created_at: "2026-01-01",
            updated_at: "2026-01-02",
            distance_meters: nil,
            place_count: 8,
            city: "New York",
            average_location_raw: "POINT(-73.98 40.76)",
            owner_name: nil,
            owner_photo_url: nil,
            owner_id: nil
        )
        let converted = ExploreList(
            placeList,
            ownerId: profile.id,
            ownerName: profile.fullName,
            ownerPhotoURL: profile.profilePhotoURL?.absoluteString
        )
        XCTAssertEqual(converted.id, "abc")
        XCTAssertEqual(converted.name, "Date spots")
        XCTAssertEqual(converted.city, "New York")
        XCTAssertEqual(converted.imageURL, "https://example.com/c.jpg")
        XCTAssertEqual(converted.ownerId, profile.id)
        XCTAssertEqual(converted.placeCount, 8)
        XCTAssertEqual(converted.latitude ?? .nan, 40.76, accuracy: 0.0001)
        XCTAssertEqual(converted.longitude ?? .nan, -73.98, accuracy: 0.0001)
        XCTAssertEqual(converted.ownerName, "Ada Lovelace")
        XCTAssertEqual(converted.ownerPhotoURL, "https://example.com/ada.jpg")
    }

    /// A featured card can open its list sheet before the row has been fetched.
    func testProvisionalFeaturedListUsesTheCardTitleAndId() {
        let config = FeaturedListConfig(
            listId: "389894C6-3EE7-49D1-8D10-86DCAE238B7D",
            title: "Hardest Tables in NYC",
            subtitle: "Live availability",
            offersFindTable: true
        )
        let provisional = ExploreList.provisional(from: config)
        XCTAssertEqual(provisional.id, config.listId)
        XCTAssertEqual(provisional.name, config.title)
        XCTAssertTrue(provisional.ownerId.isEmpty)
        XCTAssertEqual(provisional.placeCount, 0)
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

    private var profile: ProfileData {
        ProfileData(
            id: "user-1",
            firstName: "Ada",
            lastName: "Lovelace",
            email: "ada@example.com",
            profilePhotoURL: URL(string: "https://example.com/ada.jpg"),
            fullName: "Ada Lovelace"
        )
    }
}
