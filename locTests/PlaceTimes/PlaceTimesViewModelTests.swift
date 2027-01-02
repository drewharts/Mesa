//
//  PlaceTimesViewModelTests.swift
//  locTests
//
//  The place detail times flow: nothing for places without Resy or OpenTable, an automatic fetch for 2 people
//  tonight, in-place changes of party and day, the plain empty state and Retry.
//

import XCTest
@testable import loc

@MainActor
final class PlaceTimesViewModelTests: XCTestCase {
    private let calendar = PlaceTimesFixtures.calendar
    private let evening = PlaceTimesFixtures.date(2026, 12, 2, 19, 0)

    private func makeViewModel(_ fetcher: FakePlaceTimesFetcher, now: Date? = nil) -> PlaceTimesViewModel {
        let clock = now ?? evening
        return PlaceTimesViewModel(store: PlaceTimesStore(service: fetcher, now: { clock }), now: { clock }, calendar: calendar,
                                   venueTimeZone: { _ in PlaceTimesFixtures.calendar.timeZone })
    }

    func testPlaceWithoutResyOrOpenTableFetchesNothingAndStaysHidden() async {
        let fetcher = FakePlaceTimesFetcher([.success(PlaceTimesFixtures.response([]))])
        let viewModel = makeViewModel(fetcher)
        await viewModel.begin(placeId: "p1", provider: nil)
        await viewModel.begin(placeId: "p1", provider: "tock")
        await viewModel.begin(placeId: "p1", provider: "yelp")
        XCTAssertEqual(viewModel.phase, .hidden)
        XCTAssertFalse(viewModel.isVisible)
        let count = await fetcher.callCount
        XCTAssertEqual(count, 0)
    }

    func testResyPlaceFetchesTwoPeopleTonightAutomatically() async {
        let fetcher = FakePlaceTimesFetcher([.success(PlaceTimesFixtures.response([PlaceTimesFixtures.entry("resy", ["19:30", "21:00"])]))])
        let viewModel = makeViewModel(fetcher)
        await viewModel.begin(placeId: "p1", provider: "resy")
        guard case .times(let rows) = viewModel.phase else {
            XCTFail("expected times, got \(viewModel.phase)")
            return
        }
        XCTAssertEqual(rows[0].slots.map(\.time), ["19:30", "21:00"])
        let calls = await fetcher.calls
        XCTAssertEqual(calls.count, 1)
        XCTAssertEqual(calls[0].partySize, 2)
        XCTAssertEqual(calls[0].date, "2026-12-02")
        XCTAssertEqual(viewModel.selectedPartyLabel, "2 people")
        XCTAssertEqual(viewModel.selectedDayLabel, "Today")
    }

    func testOpenTableUsesTheSameFlow() async {
        let fetcher = FakePlaceTimesFetcher([.success(PlaceTimesFixtures.response([PlaceTimesFixtures.entry("opentable", ["20:00"])]))])
        let viewModel = makeViewModel(fetcher)
        await viewModel.begin(placeId: "p1", provider: "OpenTable")
        guard case .times(let rows) = viewModel.phase else {
            XCTFail("expected times")
            return
        }
        XCTAssertEqual(rows[0].displayName, "OpenTable")
    }

    func testChangingPartyRefetchesInPlaceAndOpeningTheSameSelectionAgainIsCached() async {
        let fetcher = FakePlaceTimesFetcher([.success(PlaceTimesFixtures.response([PlaceTimesFixtures.entry("resy", ["19:30"])]))])
        let viewModel = makeViewModel(fetcher)
        await viewModel.begin(placeId: "p1", provider: "resy")
        viewModel.setPartySize(4)
        await viewModel.loadTask?.value
        var calls = await fetcher.calls
        XCTAssertEqual(calls.map(\.partySize), [2, 4])
        viewModel.setPartySize(2)
        await viewModel.loadTask?.value
        calls = await fetcher.calls
        XCTAssertEqual(calls.count, 2)
        XCTAssertEqual(viewModel.selection.partySize, 2)
    }

    func testChangingTheDayRefetchesForThatDate() async {
        let fetcher = FakePlaceTimesFetcher([.success(PlaceTimesFixtures.response([PlaceTimesFixtures.entry("resy", ["19:30"])]))])
        let viewModel = makeViewModel(fetcher)
        await viewModel.begin(placeId: "p1", provider: "resy")
        viewModel.setDay(PlaceTimesFixtures.date(2026, 12, 5))
        await viewModel.loadTask?.value
        let calls = await fetcher.calls
        XCTAssertEqual(calls.map(\.date), ["2026-12-02", "2026-12-05"])
        XCTAssertTrue(viewModel.selectedDayLabel.contains("5"), viewModel.selectedDayLabel)
        XCTAssertNotEqual(viewModel.selectedDayLabel, "Today")
    }

    func testAllTimesPastTonightSaysSoAndOffersTomorrow() async {
        let late = PlaceTimesFixtures.date(2026, 12, 2, 23, 0)
        let fetcher = FakePlaceTimesFetcher([.success(PlaceTimesFixtures.response([PlaceTimesFixtures.entry("resy", ["19:00", "21:30"])]))])
        let viewModel = makeViewModel(fetcher, now: late)
        await viewModel.begin(placeId: "p1", provider: "resy")
        XCTAssertEqual(viewModel.phase, .passed)
        XCTAssertEqual(viewModel.emptyText, "Tonight's times have all passed.")
        XCTAssertTrue(viewModel.offersTomorrow)
        viewModel.showTomorrow()
        await viewModel.loadTask?.value
        guard case .times = viewModel.phase else {
            XCTFail("expected tomorrow's times, got \(viewModel.phase)")
            return
        }
        XCTAssertEqual(viewModel.selectedDayLabel, "Tomorrow")
        XCTAssertFalse(viewModel.offersTomorrow)
    }

    func testNoTablesTonightAndOnAnotherDay() async {
        let fetcher = FakePlaceTimesFetcher([.success(PlaceTimesFixtures.response([PlaceTimesFixtures.entry("resy", [])]))])
        let viewModel = makeViewModel(fetcher)
        await viewModel.begin(placeId: "p1", provider: "resy")
        XCTAssertEqual(viewModel.phase, .none)
        XCTAssertEqual(viewModel.emptyText, "No tables left tonight for 2.")
        viewModel.setPartySize(6)
        await viewModel.loadTask?.value
        XCTAssertEqual(viewModel.emptyText, "No tables left tonight for 6.")
        viewModel.setDay(PlaceTimesFixtures.date(2026, 12, 4))
        await viewModel.loadTask?.value
        XCTAssertTrue(viewModel.emptyText.hasPrefix("No tables for 6 on"))
        XCTAssertFalse(viewModel.offersTomorrow)
    }

    func testFailureIsQuietAndRetryRecovers() async {
        let good = PlaceTimesFixtures.response([PlaceTimesFixtures.entry("resy", ["19:30"])])
        let fetcher = FakePlaceTimesFetcher([.failure(.failed), .success(good)])
        let viewModel = makeViewModel(fetcher)
        await viewModel.begin(placeId: "p1", provider: "resy")
        XCTAssertEqual(viewModel.phase, .failed)
        viewModel.retry()
        await viewModel.loadTask?.value
        guard case .times = viewModel.phase else {
            XCTFail("expected times after retry, got \(viewModel.phase)")
            return
        }
    }

    func testBackendWithoutTheEndpointHidesTheSection() async {
        let fetcher = FakePlaceTimesFetcher([.failure(.unavailable)])
        let viewModel = makeViewModel(fetcher)
        await viewModel.begin(placeId: "p1", provider: "resy")
        XCTAssertEqual(viewModel.phase, .hidden)
        await viewModel.begin(placeId: "p2", provider: "resy")
        XCTAssertEqual(viewModel.phase, .hidden)
        let count = await fetcher.callCount
        XCTAssertEqual(count, 1)
    }

    func testANewPlaceResetsToTwoPeopleTonight() async {
        let fetcher = FakePlaceTimesFetcher([.success(PlaceTimesFixtures.response([PlaceTimesFixtures.entry("resy", ["19:30"])]))])
        let viewModel = makeViewModel(fetcher)
        await viewModel.begin(placeId: "p1", provider: "resy")
        viewModel.setPartySize(5)
        await viewModel.loadTask?.value
        await viewModel.begin(placeId: "p2", provider: "resy")
        XCTAssertEqual(viewModel.selection.partySize, 2)
        XCTAssertEqual(viewModel.selectedDayLabel, "Today")
    }

    func testSlowStaleAnswerNeverOverwritesANewerSelection() async {
        let first = PlaceTimesFixtures.response([PlaceTimesFixtures.entry("resy", ["19:30"])])
        let second = PlaceTimesFixtures.response([PlaceTimesFixtures.entry("resy", ["20:00"])])
        let fetcher = FakePlaceTimesFetcher([.success(first), .success(second)], delayNanoseconds: 150_000_000)
        let viewModel = makeViewModel(fetcher)
        let started = Task { await viewModel.begin(placeId: "p1", provider: "resy") }
        try? await Task.sleep(nanoseconds: 40_000_000)
        viewModel.setPartySize(3)
        await started.value
        await viewModel.loadTask?.value
        guard case .times(let rows) = viewModel.phase else {
            XCTFail("expected times, got \(viewModel.phase)")
            return
        }
        XCTAssertEqual(rows[0].slots.map(\.time), ["20:00"])
        XCTAssertEqual(viewModel.selection.partySize, 3)
        let calls = await fetcher.calls
        XCTAssertEqual(calls.map(\.partySize), [2, 3])
    }
}
