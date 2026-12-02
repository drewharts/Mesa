//
//  PlaceTimesTestSupport.swift
//  locTests
//
//  Shared fixtures for the place detail reservation times tests: a fixed calendar and clock, response builders
//  and a counting fake fetcher.
//

import Foundation
@testable import loc

enum PlaceTimesFixtures {
    /// New York, so "local today" differs from the UTC date late in the evening.
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }

    /// A moment in New York local time.
    static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    static func slot(_ time: String, _ type: String? = "Dining Room") -> TableSlot {
        TableSlot(time: time, type: type)
    }

    static func entry(_ provider: String, _ times: [String], status: TableAvailabilityStatus? = nil) -> PlaceTableAvailability {
        PlaceTableAvailability(placeId: "p1", provider: provider, slots: times.map { slot($0) },
                               bookingURL: "https://example.com/\(provider)?seats=2",
                               status: status ?? (times.isEmpty ? .noTables : .available))
    }

    static func response(_ places: [PlaceTableAvailability]) -> TableAvailabilityResponse {
        TableAvailabilityResponse(checked: places.count, places: places)
    }
}

/// Counts calls and returns scripted results; an actor so it is safely Sendable.
actor FakePlaceTimesFetcher: PlaceTimesFetching {
    private(set) var calls: [(placeId: String, partySize: Int, date: String)] = []
    private var results: [Result<TableAvailabilityResponse, TableAvailabilityError>]
    private let delayNanoseconds: UInt64

    /// `results` are returned in order; the last one repeats.
    init(_ results: [Result<TableAvailabilityResponse, TableAvailabilityError>], delayNanoseconds: UInt64 = 0) {
        self.results = results
        self.delayNanoseconds = delayNanoseconds
    }

    var callCount: Int { calls.count }

    /// Records the call, optionally waits, then returns the next scripted result.
    func times(placeId: String, selection: PlaceTimesSelection) async throws -> TableAvailabilityResponse {
        calls.append((placeId, selection.partySize, selection.dateString(calendar: PlaceTimesFixtures.calendar)))
        if delayNanoseconds > 0 { try? await Task.sleep(nanoseconds: delayNanoseconds) }
        let next = results.count > 1 ? results.removeFirst() : results[0]
        return try next.get()
    }
}
