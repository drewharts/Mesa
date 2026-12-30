//
//  PlaceTimesSelection.swift
//  loc
//
//  The party size and day behind the reservation times on place detail, plus the pure date, label and
//  slot-filtering rules. Defaults to a party of 2 on the user's local today.
//

import Foundation

struct PlaceTimesSelection: Equatable {
    static let partySizeRange = 1...8
    static let defaultPartySize = 2
    /// How many days the date menu offers, starting today.
    static let dayCount = 14
    /// The window requested from the backend; the results are cached per venue, day and party, not per window.
    static let windowStart = "00:00"
    static let windowEnd = "23:59"

    private(set) var partySize: Int
    /// Start of the selected day in the user's calendar.
    private(set) var day: Date

    /// Creates a selection, clamping the party size to 1...8 and snapping the day to its start.
    init(partySize: Int = PlaceTimesSelection.defaultPartySize, day: Date, calendar: Calendar = .current) {
        self.partySize = min(max(partySize, Self.partySizeRange.lowerBound), Self.partySizeRange.upperBound)
        self.day = calendar.startOfDay(for: day)
    }

    /// Party of 2 on the user's local today.
    static func tonight(now: Date, calendar: Calendar = .current) -> PlaceTimesSelection {
        PlaceTimesSelection(day: now, calendar: calendar)
    }

    /// The same party on another day.
    func with(day newDay: Date, calendar: Calendar = .current) -> PlaceTimesSelection {
        PlaceTimesSelection(partySize: partySize, day: newDay, calendar: calendar)
    }

    /// The same day with another party size (clamped).
    func with(partySize newSize: Int, calendar: Calendar = .current) -> PlaceTimesSelection {
        PlaceTimesSelection(partySize: newSize, day: day, calendar: calendar)
    }

    /// The same party on the day after the selected one.
    func nextDay(calendar: Calendar = .current) -> PlaceTimesSelection {
        with(day: calendar.date(byAdding: .day, value: 1, to: day) ?? day, calendar: calendar)
    }

    /// True when the selected day is the user's local today.
    func isToday(now: Date, calendar: Calendar = .current) -> Bool {
        calendar.isDate(day, inSameDayAs: now)
    }

    /// "YYYY-MM-DD" in the user's calendar.
    func dateString(calendar: Calendar = .current) -> String {
        TableTimeFormat.dateString(day, calendar: calendar)
    }

    /// The availability request for this selection.
    func request(calendar: Calendar = .current) -> TableAvailabilityRequest {
        TableAvailabilityRequest(partySize: partySize, date: dateString(calendar: calendar),
                                 timeStart: Self.windowStart, timeEnd: Self.windowEnd)
    }

    // MARK: - Days and labels

    /// The days the date menu offers: today and the following days.
    static func days(from now: Date, calendar: Calendar = .current) -> [Date] {
        let today = calendar.startOfDay(for: now)
        return (0..<dayCount).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
    }

    /// "Today", "Tomorrow", otherwise "Fri, Dec 4".
    static func dayLabel(_ day: Date, now: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        let today = calendar.startOfDay(for: now)
        if calendar.isDate(day, inSameDayAs: today) { return "Today" }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: today), calendar.isDate(day, inSameDayAs: tomorrow) {
            return "Tomorrow"
        }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = locale
        formatter.setLocalizedDateFormatFromTemplate("EEEMMMd")
        return formatter.string(from: day)
    }

    /// "1 person", "2 people".
    static func partyLabel(_ size: Int) -> String {
        size == 1 ? "1 person" : "\(size) people"
    }

    /// "7:30 PM" for minutes after midnight.
    static func timeLabel(minutes: Int) -> String {
        let clamped = min(max(minutes, 0), 24 * 60 - 1)
        let hour24 = clamped / 60
        let hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12
        return String(format: "%d:%02d %@", hour12, clamped % 60, hour24 < 12 ? "AM" : "PM")
    }

    // MARK: - Slots

    /// Every bookable slot for the day, preserving distinct seating types at the same time and keeping
    /// after-midnight slots after 23:59. On today, compares against the venue's local clock when known.
    func visibleSlots(_ slots: [TableSlot], now: Date, calendar: Calendar = .current,
                      venueTimeZone: TimeZone? = nil) -> [TableSlot] {
        var venueCal = calendar
        if let venueTimeZone {
            venueCal.timeZone = venueTimeZone
        }
        let parts = venueCal.dateComponents([.hour, .minute], from: now)
        // The selected day is stored in the user's calendar; compare calendar dates, not the stored instant,
        // against the venue's current date.
        let selectedDay = dateString(calendar: calendar)
        let venueToday = TableTimeFormat.dateString(now, calendar: venueCal)
        let venueYesterday = TableTimeFormat.dateString(venueCal.date(byAdding: .day, value: -1, to: now) ?? now, calendar: venueCal)
        var nowMinutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        var onlyUpcoming = selectedDay == venueToday
        if venueTimeZone != nil && selectedDay < venueToday {
            onlyUpcoming = true
            nowMinutes = selectedDay == venueYesterday ? nowMinutes + 24 * 60 : Int.max
        }
        var seen = Set<String>()
        return slots
            .compactMap { slot -> (Int, TableSlot)? in
                guard let sortMin = slot.sortMinutes else { return nil }
                return (sortMin, slot)
            }
            .filter { !onlyUpcoming || $0.0 >= nowMinutes }
            .sorted {
                $0.0 != $1.0 ? $0.0 < $1.0 : $0.1.normalizedType < $1.1.normalizedType
            }
            .filter { seen.insert("\($0.0)|\($0.1.normalizedType)").inserted }
            .map { $0.1 }
    }
}
