//
//  PlaceTimesStoreTests.swift
//  locTests
//
//  Caching and de-duplication of place detail reservation times: one fetch per place, day and party.
//

import os
import XCTest
@testable import loc

final class PlaceTimesStoreTests: XCTestCase {
    private let calendar = PlaceTimesFixtures.calendar
    private let ok = PlaceTimesFixtures.response([PlaceTimesFixtures.entry("resy", ["19:00"])])
    private var selection: PlaceTimesSelection {
        PlaceTimesSelection.tonight(now: PlaceTimesFixtures.date(2026, 12, 2, 18), calendar: calendar)
    }

    func testConcurrentIdenticalRequestsShareOneFetch() async throws {
        let fetcher = FakePlaceTimesFetcher([.success(ok)], delayNanoseconds: 100_000_000)
        let store = PlaceTimesStore(service: fetcher)
        let current = selection
        async let first = store.times(placeId: "p1", selection: current)
        async let second = store.times(placeId: "P1", selection: current)
        let responses = try await [first, second]
        XCTAssertEqual(responses[0], responses[1])
        let count = await fetcher.callCount
        XCTAssertEqual(count, 1)
    }

    func testReopeningWithinFiveMinutesIsServedFromCacheThenRefetchedAfterwards() async throws {
        let clock = OSAllocatedUnfairLock(initialState: PlaceTimesFixtures.date(2026, 12, 2, 18))
        let fetcher = FakePlaceTimesFetcher([.success(ok)])
        let store = PlaceTimesStore(service: fetcher, now: { clock.withLock { $0 } })
        _ = try await store.times(placeId: "p1", selection: selection)
        clock.withLock { $0 = $0.addingTimeInterval(PlaceTimesStore.successTimeToLive - 1) }
        _ = try await store.times(placeId: "p1", selection: selection)
        var count = await fetcher.callCount
        XCTAssertEqual(count, 1)
        clock.withLock { $0 = $0.addingTimeInterval(2) }
        _ = try await store.times(placeId: "p1", selection: selection)
        count = await fetcher.callCount
        XCTAssertEqual(count, 2)
    }

    func testDifferentPartyOrDayOrPlaceIsAnotherFetch() async throws {
        let fetcher = FakePlaceTimesFetcher([.success(ok)])
        let store = PlaceTimesStore(service: fetcher)
        let base = selection
        _ = try await store.times(placeId: "p1", selection: base)
        _ = try await store.times(placeId: "p1", selection: base.with(partySize: 4, calendar: calendar))
        _ = try await store.times(placeId: "p1", selection: base.nextDay(calendar: calendar))
        _ = try await store.times(placeId: "p2", selection: base)
        let count = await fetcher.callCount
        XCTAssertEqual(count, 4)
    }

    func testAFailureIsRememberedBrieflyButRetryGoesThrough() async throws {
        let fetcher = FakePlaceTimesFetcher([.failure(.failed), .success(ok)])
        let store = PlaceTimesStore(service: fetcher)
        do {
            _ = try await store.times(placeId: "p1", selection: selection)
            XCTFail("expected a failure")
        } catch {
            XCTAssertEqual(error as? TableAvailabilityError, .failed)
        }
        do {
            _ = try await store.times(placeId: "p1", selection: selection)
            XCTFail("expected the cached failure")
        } catch {
            XCTAssertEqual(error as? TableAvailabilityError, .failed)
        }
        var count = await fetcher.callCount
        XCTAssertEqual(count, 1)
        let response = try await store.times(placeId: "p1", selection: selection, forceRefresh: true)
        XCTAssertEqual(response, ok)
        count = await fetcher.callCount
        XCTAssertEqual(count, 2)
    }

    func testAnUnavailableBackendStopsAllFurtherFetches() async {
        let fetcher = FakePlaceTimesFetcher([.failure(.unavailable)])
        let store = PlaceTimesStore(service: fetcher)
        _ = try? await store.times(placeId: "p1", selection: selection)
        let offered = await store.isOffered
        XCTAssertFalse(offered)
        _ = try? await store.times(placeId: "p2", selection: selection)
        let count = await fetcher.callCount
        XCTAssertEqual(count, 1)
    }
}
