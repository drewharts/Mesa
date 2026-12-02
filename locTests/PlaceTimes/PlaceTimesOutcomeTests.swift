//
//  PlaceTimesOutcomeTests.swift
//  locTests
//
//  How an availability response is interpreted for place detail: times, past times, none, failure, unsupported.
//

import XCTest
@testable import loc

final class PlaceTimesOutcomeTests: XCTestCase {
    private let calendar = PlaceTimesFixtures.calendar
    private let evening = PlaceTimesFixtures.date(2026, 12, 2, 19, 0)

    private func outcome(_ places: [PlaceTableAvailability], now: Date? = nil, nextDay: Bool = false) -> PlaceTimesOutcome {
        let now = now ?? evening
        var selection = PlaceTimesSelection.tonight(now: now, calendar: calendar)
        if nextDay { selection = selection.nextDay(calendar: calendar) }
        return PlaceTimesOutcome.make(from: PlaceTimesFixtures.response(places), selection: selection, now: now, calendar: calendar)
    }

    func testResyTimesBecomeAProviderRowWithItsBookingLink() {
        guard case .times(let rows) = outcome([PlaceTimesFixtures.entry("resy", ["19:30", "21:00"])]) else {
            XCTFail("expected times")
            return
        }
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0].displayName, "Resy")
        XCTAssertEqual(rows[0].logoAssetName, "ReserveLogoResy")
        XCTAssertEqual(rows[0].slots.map(\.time), ["19:30", "21:00"])
        XCTAssertEqual(rows[0].bookingURL?.absoluteString, "https://example.com/resy?seats=2")
    }

    func testBothProvidersKeepResponseOrder() {
        guard case .times(let rows) = outcome([PlaceTimesFixtures.entry("resy", ["20:00"]),
                                               PlaceTimesFixtures.entry("opentable", ["20:15"])]) else {
            XCTFail("expected times")
            return
        }
        XCTAssertEqual(rows.map(\.displayName), ["Resy", "OpenTable"])
    }

    func testEveryTimeAlreadyStartedTonightIsPassedNotNone() {
        let late = PlaceTimesFixtures.date(2026, 12, 2, 22, 45)
        XCTAssertEqual(outcome([PlaceTimesFixtures.entry("resy", ["19:00", "22:30"])], now: late), .passed)
    }

    func testTheSameTimesOnTomorrowAreStillShown() {
        let late = PlaceTimesFixtures.date(2026, 12, 2, 22, 45)
        guard case .times(let rows) = outcome([PlaceTimesFixtures.entry("resy", ["19:00"])], now: late, nextDay: true) else {
            XCTFail("expected times")
            return
        }
        XCTAssertEqual(rows[0].slots.count, 1)
    }

    func testNoSlotsIsNone() {
        XCTAssertEqual(outcome([PlaceTimesFixtures.entry("resy", [])]), .none)
    }

    func testAnErrorWithNoTimesIsFailedNeverNone() {
        XCTAssertEqual(outcome([PlaceTimesFixtures.entry("resy", [], status: .error)]), .failed)
        XCTAssertEqual(outcome([PlaceTimesFixtures.entry("resy", []), PlaceTimesFixtures.entry("opentable", [], status: .error)]), .failed)
        XCTAssertEqual(outcome([PlaceTimesFixtures.entry("resy", [], status: .unknown)]), .failed)
    }

    func testOneProviderFailingDoesNotHideTheOthersTimes() {
        guard case .times(let rows) = outcome([PlaceTimesFixtures.entry("resy", [], status: .error),
                                               PlaceTimesFixtures.entry("opentable", ["20:00"])]) else {
            XCTFail("expected times")
            return
        }
        XCTAssertEqual(rows.map(\.displayName), ["OpenTable"])
    }

    func testNoSupportedProviderIsUnsupported() {
        XCTAssertEqual(outcome([]), .unsupported)
        XCTAssertEqual(outcome([PlaceTimesFixtures.entry("tock", ["19:00"])]), .unsupported)
    }
}
