//
//  PlaceProviderTimes.swift
//  loc
//
//  The bookable times one reservation provider (Resy, OpenTable) offers for a place on the selected day.
//

import Foundation

struct PlaceProviderTimes: Equatable, Identifiable {
    /// Lowercased backend key, e.g. "resy".
    let provider: String
    let displayName: String
    let logoAssetName: String?
    let slots: [TableSlot]
    /// The provider's own booking page for the selected day and party; tapping a time opens it.
    let bookingURL: URL?

    var id: String { provider }
}
