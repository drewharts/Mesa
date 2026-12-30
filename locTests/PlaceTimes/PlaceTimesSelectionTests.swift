//
//  PlaceTimesSelectionTests.swift
//  locTests
//
//  Date and party logic behind the reservation times on place detail: local-day defaults, party clamping,
//  the day menu, labels, past-slot filtering and the request body.
//

import XCTest
@testable import loc

final class PlaceTimesSelectionTests: XCTestCase {
    private let calendar = PlaceTimesFixtures.calendar

    /// A moment in New York local time.
    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        PlaceTimesFixtures.date(year, month, day, hour, minute)
    }

    // MARK: - Defaults

    func testDefaultsToPartyOfTwoOnTheLocalDayEvenWhenUTCIsAlreadyTomorrow() {
        let lateEvening = date(2026, 12, 2, 21, 30)
        let selection = PlaceTimesSelection.tonight(now: lateEvening, calendar: calendar)
        XCTAssertEqual(selection.partySize, 2)
        XCTAssertEqual(selection.dateString(calendar: calendar), "2026-12-02")
        XCTAssertTrue(selection.isToday(now: lateEvening, calendar: calendar))
    }

    func testPartySizeIsClampedToOneThroughEight() {
        let day = date(2026, 12, 2)
        XCTAssertEqual(PlaceTimesSelection(partySize: 0, day: day, calendar: calendar).partySize, 1)
        XCTAssertEqual(PlaceTimesSelection(partySize: 9, day: day, calendar: calendar).partySize, 8)
        XCTAssertEqual(PlaceTimesSelection(partySize: 4, day: day, calendar: calendar).with(partySize: 20, calendar: calendar).partySize, 8)
    }

    func testChangingOneFieldKeepsTheOther() {
        let selection = PlaceTimesSelection(partySize: 5, day: date(2026, 12, 2, 18), calendar: calendar)
        XCTAssertEqual(selection.with(day: date(2026, 12, 5, 9), calendar: calendar).partySize, 5)
        XCTAssertEqual(selection.with(partySize: 3, calendar: calendar).dateString(calendar: calendar), "2026-12-02")
        XCTAssertEqual(selection.nextDay(calendar: calendar).dateString(calendar: calendar), "2026-12-03")
    }

    func testNextDayCrossesMonthAndDaylightSavingBoundaries() {
        let endOfMonth = PlaceTimesSelection(day: date(2026, 12, 31, 23, 50), calendar: calendar)
        XCTAssertEqual(endOfMonth.nextDay(calendar: calendar).dateString(calendar: calendar), "2027-01-01")
        let beforeSpringForward = PlaceTimesSelection(day: date(2027, 3, 13, 20), calendar: calendar)
        XCTAssertEqual(beforeSpringForward.nextDay(calendar: calendar).dateString(calendar: calendar), "2027-03-14")
    }

    // MARK: - Day menu and labels

    func testDayMenuStartsTodayAndHasFourteenConsecutiveDays() {
        let days = PlaceTimesSelection.days(from: date(2026, 12, 2, 22), calendar: calendar)
        XCTAssertEqual(days.count, 14)
        XCTAssertEqual(TableTimeFormat.dateString(days[0], calendar: calendar), "2026-12-02")
        XCTAssertEqual(TableTimeFormat.dateString(days[13], calendar: calendar), "2026-12-15")
    }

    func testDayLabels() {
        let now = date(2026, 12, 2, 22)
        let locale = Locale(identifier: "en_US")
        XCTAssertEqual(PlaceTimesSelection.dayLabel(date(2026, 12, 2), now: now, calendar: calendar, locale: locale), "Today")
        XCTAssertEqual(PlaceTimesSelection.dayLabel(date(2026, 12, 3), now: now, calendar: calendar, locale: locale), "Tomorrow")
        XCTAssertEqual(PlaceTimesSelection.dayLabel(date(2026, 12, 4), now: now, calendar: calendar, locale: locale), "Fri, Dec 4")
    }

    func testPartyAndTimeLabels() {
        XCTAssertEqual(PlaceTimesSelection.partyLabel(1), "1 person")
        XCTAssertEqual(PlaceTimesSelection.partyLabel(2), "2 people")
        XCTAssertEqual(PlaceTimesSelection.timeLabel(minutes: 0), "12:00 AM")
        XCTAssertEqual(PlaceTimesSelection.timeLabel(minutes: 12 * 60), "12:00 PM")
        XCTAssertEqual(PlaceTimesSelection.timeLabel(minutes: 19 * 60 + 30), "7:30 PM")
        XCTAssertEqual(PlaceTimesSelection.timeLabel(minutes: 9 * 60 + 5), "9:05 AM")
    }

    // MARK: - Slots

    func testTodayHidesTimesThatHaveStartedKeepsTheCurrentMinute() {
        let now = date(2026, 12, 2, 19, 30)
        let selection = PlaceTimesSelection.tonight(now: now, calendar: calendar)
        let slots = ["18:00", "19:29", "19:30", "21:00"].map { PlaceTimesFixtures.slot($0) }
        XCTAssertEqual(selection.visibleSlots(slots, now: now, calendar: calendar).map(\.time), ["19:30", "21:00"])
    }

    func testFutureDaysKeepEveryTime() {
        let now = date(2026, 12, 2, 23, 0)
        let selection = PlaceTimesSelection.tonight(now: now, calendar: calendar).nextDay(calendar: calendar)
        let slots = ["12:00", "18:00"].map { PlaceTimesFixtures.slot($0) }
        XCTAssertEqual(selection.visibleSlots(slots, now: now, calendar: calendar).map(\.time), ["12:00", "18:00"])
    }

    func testSlotsPreserveDistinctSeatingTypesAndDropExactDuplicatesAndMalformed() {
        let now = date(2026, 12, 2, 9)
        let selection = PlaceTimesSelection.tonight(now: now, calendar: calendar)
        let slots = [
            TableSlot(time: "20:00", type: "Dining Room"),
            TableSlot(time: "19:00"),
            TableSlot(time: "20:00", type: "Bar "),
            TableSlot(time: "20:00", type: "Bar"),
            TableSlot(time: "soon")
        ]
        let visible = selection.visibleSlots(slots, now: now, calendar: calendar)
        XCTAssertEqual(visible.map(\.time), ["19:00", "20:00", "20:00"])
        XCTAssertEqual(visible.map(\.normalizedType), ["", "Bar", "Dining Room"])
    }

    func testNextDayMidnightSlotsSortAfter2345AndStayVisibleTonight() {
        let lateEvening = date(2026, 12, 2, 23, 0)
        let selection = PlaceTimesSelection.tonight(now: lateEvening, calendar: calendar)
        let slots = [
            TableSlot(time: "00:00", type: "Dining Room", nextDay: true),
            TableSlot(time: "23:45", type: "Dining Room"),
            TableSlot(time: "23:15", type: "Bar")
        ]
        let visible = selection.visibleSlots(slots, now: lateEvening, calendar: calendar)
        XCTAssertEqual(visible.map(\.time), ["23:15", "23:45", "00:00"])
        XCTAssertEqual(visible.last?.nextDay, true)
    }

    func testVenueTimeZonePreventsDroppingUpcomingWestCoastSlotsFromEastCoast() {
        // 9:00 PM New York = 6:00 PM Los Angeles: 6:30 PM LA slot is still upcoming.
        let ninePmNY = date(2026, 12, 2, 21, 0)
        let selection = PlaceTimesSelection.tonight(now: ninePmNY, calendar: calendar)
        let laZone = TimeZone(identifier: "America/Los_Angeles")
        let slots = [TableSlot(time: "17:30", type: "Patio"), TableSlot(time: "18:30", type: "Dining Room")]
        let visible = selection.visibleSlots(slots, now: ninePmNY, calendar: calendar, venueTimeZone: laZone)
        XCTAssertEqual(visible.map(\.time), ["18:30"])
    }

    // MARK: - Request

    func testRequestBodyCarriesLocalDatePartyAndFullDayWindow() throws {
        let selection = PlaceTimesSelection(partySize: 4, day: date(2026, 12, 2, 22), calendar: calendar)
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(selection.request(calendar: calendar))) as? [String: Any]
        XCTAssertEqual(object?["party_size"] as? Int, 4)
        XCTAssertEqual(object?["date"] as? String, "2026-12-02")
        XCTAssertEqual(object?["time_start"] as? String, "00:00")
        XCTAssertEqual(object?["time_end"] as? String, "23:59")
        XCTAssertNil(object?["place_ids"])
    }

    func testURLRequestTargetsThePlaceEndpointWithAuth() throws {
        let selection = PlaceTimesSelection.tonight(now: date(2026, 12, 2), calendar: calendar)
        let request = try PlaceTimesService.makeRequest(baseURL: "https://api.example.com", placeId: "AB-12",
                                                        selection: selection, accessToken: "tok", calendar: calendar)
        XCTAssertEqual(request.url?.absoluteString, "https://api.example.com/places/AB-12/availability")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer tok")
    }
}
