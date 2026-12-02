//
//  CitySaveBannerViewModelTests.swift
//  locTests
//
//  Optimistic one-tap save feedback: the banner appears immediately, a second tap is
//  ignored while a save is in flight, and a failed persist rolls the banner back.
//

import XCTest
@testable import loc

@MainActor
final class CitySaveBannerViewModelTests: XCTestCase {

    // MARK: - Helpers

    private func place(name: String = "313 NEW YORK", city: String? = "New York City", address: String? = nil, placeholder: Bool = false) -> DetailPlace {
        var place = DetailPlace()
        if placeholder { place.id = DetailPlace.placeholderUUID }
        place.name = name
        place.city = city
        place.address = address
        return place
    }

    private func addedSummary(listName: String = "New York City") -> CitySaveSummary {
        var summary = CitySaveSummary()
        summary.added = 1
        summary.listNames = [listName]
        return summary
    }

    // MARK: - Optimistic list name

    func testOptimisticListNameUsesPlaceCity() {
        XCTAssertEqual(
            CitySaveBannerViewModel.optimisticListName(for: [place(city: "Los Angeles")]),
            "Los Angeles"
        )
    }

    func testOptimisticListNameFallsBackToSavedWhenCityUnknown() {
        XCTAssertEqual(
            CitySaveBannerViewModel.optimisticListName(for: [place(city: nil, address: nil)]),
            CityListMatcher.fallbackListName
        )
    }

    func testOptimisticMessageForOnePlace() {
        XCTAssertEqual(
            CitySaveBannerViewModel.optimisticMessage(for: [place(city: "Chicago")]),
            "Added to Chicago"
        )
    }

    func testPlacesToSaveKeepsPlaceholderSearchResults() {
        let unresolved = place(name: "Loading", city: nil, placeholder: true)
        let resolved = place(name: "Semma")
        let result = CitySaveBannerViewModel.placesToSave([unresolved, resolved])
        XCTAssertEqual(Set(result.map(\.name)), ["Loading", "Semma"])
    }

    // MARK: - Immediate feedback

    func testBeginSaveShowsBannerAndSetsIsSavingBeforeNetwork() {
        let banner = CitySaveBannerViewModel()
        XCTAssertTrue(banner.beginSave([place()]))
        XCTAssertTrue(banner.isSaving)
        XCTAssertFalse(banner.isError)
        XCTAssertEqual(banner.message, "Added to New York City")
        XCTAssertEqual(banner.savedPlaces.map(\.name), ["313 NEW YORK"])
    }

    func testBeginSaveIgnoredWhileAlreadySaving() {
        let banner = CitySaveBannerViewModel()
        XCTAssertTrue(banner.beginSave([place()]))
        XCTAssertFalse(banner.beginSave([place(name: "Other", city: "Chicago")]))
        XCTAssertEqual(banner.message, "Added to New York City")
        XCTAssertEqual(banner.savedPlaces.map(\.name), ["313 NEW YORK"])
        XCTAssertTrue(banner.isSaving)
    }

    func testBeginSaveReturnsFalseForEmptyInput() {
        let banner = CitySaveBannerViewModel()
        XCTAssertFalse(banner.beginSave([]))
        XCTAssertFalse(banner.isSaving)
        XCTAssertNil(banner.message)
    }

    func testSaveShowsOptimisticBannerBeforePerformCompletes() async {
        let banner = CitySaveBannerViewModel()
        let started = expectation(description: "perform started")
        let finish = expectation(description: "perform may finish")

        let task = Task { @MainActor in
            let saved = await banner.save([place()]) { places in
                started.fulfill()
                await fulfillment(of: [finish], timeout: 2)
                XCTAssertEqual(places.map(\.name), ["313 NEW YORK"])
                return self.addedSummary()
            }
            XCTAssertTrue(saved)
        }

        await fulfillment(of: [started], timeout: 2)
        XCTAssertTrue(banner.isSaving)
        XCTAssertEqual(banner.message, "Added to New York City")
        finish.fulfill()
        await task.value
        XCTAssertFalse(banner.isSaving)
        XCTAssertEqual(banner.message, "Added to New York City")
    }

    // MARK: - Double tap

    func testSecondSaveWhileInFlightDoesNotRunPerformAgain() async {
        let banner = CitySaveBannerViewModel()
        XCTAssertTrue(banner.beginSave([place()]))

        let started = expectation(description: "first perform started")
        let finish = expectation(description: "first perform may finish")
        var performCount = 0

        let first = Task { @MainActor in
            await banner.save([place()]) { _ in
                performCount += 1
                started.fulfill()
                await fulfillment(of: [finish], timeout: 2)
                return self.addedSummary()
            }
        }

        await fulfillment(of: [started], timeout: 2)
        let secondResult = await banner.save([place(name: "Other")]) { _ in
            performCount += 1
            XCTFail("second save must not persist again")
            return self.addedSummary(listName: "Chicago")
        }
        XCTAssertFalse(secondResult)
        XCTAssertEqual(banner.message, "Added to New York City")
        XCTAssertTrue(banner.isSaving)

        finish.fulfill()
        let firstResult = await first.value
        XCTAssertTrue(firstResult)
        XCTAssertEqual(performCount, 1)
        XCTAssertFalse(banner.isSaving)
    }

    // MARK: - Failure and success

    func testFailedSaveShowsErrorBannerAndReturnsFalse() async {
        let banner = CitySaveBannerViewModel()
        let saved = await banner.save([place()]) { _ in
            CitySaveSummary()
        }
        XCTAssertFalse(saved)
        XCTAssertFalse(banner.isSaving)
        XCTAssertTrue(banner.isError)
        XCTAssertEqual(banner.message, "Couldn't save. Try again.")
    }

    func testSuccessfulSaveReplacesOptimisticTextWithResolvedListName() async {
        let banner = CitySaveBannerViewModel()
        let unsited = place(city: nil, address: nil)
        XCTAssertEqual(CitySaveBannerViewModel.optimisticMessage(for: [unsited]), "Added to Saved")

        let saved = await banner.save([unsited]) { _ in
            self.addedSummary(listName: "New York City")
        }
        XCTAssertTrue(saved)
        XCTAssertFalse(banner.isSaving)
        XCTAssertFalse(banner.isError)
        XCTAssertEqual(banner.message, "Added to New York City")
    }
}
