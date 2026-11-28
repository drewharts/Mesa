//
//  PlaceDetailInfoRows.swift
//  loc
//
//  Which compact info rows (hours, address, price, map) place detail shows for a place. Each row is
//  nil when the data is missing, so rows collapse instead of showing empty placeholders. Phone and
//  website are not rows: their action pills already cover them whenever the data exists.
//

import CoreLocation

struct PlaceDetailInfoRows: Equatable {
    /// Color family of the hours status dot.
    enum HoursTone: Equatable {
        case open, caution, closed, neutral
    }

    struct Hours: Equatable {
        let summary: String
        let tone: HoursTone
        /// True when the full week can be listed (the place has opening hours).
        let canExpand: Bool
    }

    let hours: Hours?
    let address: String?
    let price: String?
    /// True when the place has a usable coordinate for the map snapshot.
    let hasMap: Bool

    static let empty: PlaceDetailInfoRows = PlaceDetailInfoRows(hours: nil, address: nil, price: nil, hasMap: false)

    /// Whether any row has something to show.
    var isEmpty: Bool { self == .empty }

    /// Builds the rows from the place and its live open status.
    static func make(place: DetailPlace, status: OpenStatus, changeText: String?, category: String?) -> PlaceDetailInfoRows {
        PlaceDetailInfoRows(
            hours: hoursRow(openHours: place.openHours, status: status, changeText: changeText),
            address: trimmed(place.address),
            price: priceLine(priceLevel: place.priceLevel, category: category),
            hasMap: place.coordinate?.isValidForNavigation == true
        )
    }

    // MARK: - Hours

    /// Today's status line ("Open · Closes 11 PM"); nil when there is neither a status nor hours.
    static func hoursRow(openHours: [String]?, status: OpenStatus, changeText: String?) -> Hours? {
        let hasHours = !(openHours ?? []).isEmpty
        guard status.shouldDisplay || hasHours else { return nil }
        return Hours(summary: hoursSummary(status: status, changeText: changeText), tone: tone(for: status), canExpand: hasHours)
    }

    /// "Open · Closes 11 PM" style summary; "Hours" when the status is unknown.
    static func hoursSummary(status: OpenStatus, changeText: String?) -> String {
        guard status.shouldDisplay else { return "Hours" }
        if case .alwaysOpen = status { return status.displayText }
        guard let changeText, !changeText.isEmpty else { return status.displayText }
        return "\(status.displayText) · \(changeText)"
    }

    /// Dot color family for a status.
    static func tone(for status: OpenStatus) -> HoursTone {
        switch status {
        case .open, .alwaysOpen: return .open
        case .closingSoon, .openingSoon: return .caution
        case .closed: return .closed
        case .temporarilyClosed, .permanentlyClosed, .unknown: return .neutral
        }
    }

    // MARK: - Price

    /// "$$ · Italian"; nil when the price level is missing or unrecognized (the category alone is not a price row).
    static func priceLine(priceLevel: String?, category: String?) -> String? {
        guard let dollars = dollarSigns(from: priceLevel) else { return nil }
        guard let category = trimmed(category) else { return dollars }
        return "\(dollars) · \(category)"
    }

    /// Normalizes "$$", "2" and "PRICE_LEVEL_MODERATE" to dollar signs (1-4); nil for anything else.
    static func dollarSigns(from priceLevel: String?) -> String? {
        guard let raw = trimmed(priceLevel) else { return nil }
        if raw.contains("$") { return raw }
        let levels: [String: Int] = [
            "PRICE_LEVEL_FREE": 0, "PRICE_LEVEL_INEXPENSIVE": 1, "PRICE_LEVEL_MODERATE": 2,
            "PRICE_LEVEL_EXPENSIVE": 3, "PRICE_LEVEL_VERY_EXPENSIVE": 4
        ]
        guard let level = Int(raw) ?? levels[raw.uppercased()], (1...4).contains(level) else { return nil }
        return String(repeating: "$", count: level)
    }

    /// The string without surrounding whitespace, nil when blank.
    private static func trimmed(_ text: String?) -> String? {
        guard let value = text?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        return value
    }
}
