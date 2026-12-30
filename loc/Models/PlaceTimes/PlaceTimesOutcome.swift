//
//  PlaceTimesOutcome.swift
//  loc
//
//  What a place's availability response means for the place detail section: times to show, a plain
//  empty state, a quiet failure, or nothing at all when the place has no supported provider.
//

import Foundation

enum PlaceTimesOutcome: Equatable {
    /// At least one provider has times that have not started yet.
    case times([PlaceProviderTimes])
    /// Today only: the provider had times but every one has already started.
    case passed
    /// The providers answered and have no tables that day for this party.
    case none
    /// A provider could not be checked and no times were found elsewhere; "none" would be misleading.
    case failed
    /// The place has no Resy or OpenTable entry; the section stays hidden.
    case unsupported

    /// True for the providers whose times Mesa shows inline: Resy and OpenTable (Tock and the others only get the Reserve button).
    static func supportsInlineTimes(provider: String?) -> Bool {
        let key = (provider ?? "").lowercased().filter { $0.isLetter || $0.isNumber }
        return key == "resy" || key == "opentable"
    }

    /// Interprets a response for the selection at `now`.
    static func make(from response: TableAvailabilityResponse, selection: PlaceTimesSelection,
                     now: Date, calendar: Calendar = .current, venueTimeZone: TimeZone? = nil) -> PlaceTimesOutcome {
        let known = response.places.filter { PlaceTimesOutcome.supportsInlineTimes(provider: $0.provider) }
        guard !known.isEmpty else { return .unsupported }

        var providers: [PlaceProviderTimes] = []
        var hadPastTimes = false
        var anyFailed = false
        for place in known {
            guard let name = ReservationLink.providerDisplayName(place.provider) else { continue }
            switch place.status {
            case .available, .noTables:
                let visible = selection.visibleSlots(place.slots, now: now, calendar: calendar, venueTimeZone: venueTimeZone)
                if visible.isEmpty {
                    hadPastTimes = hadPastTimes || !place.slots.isEmpty
                } else {
                    providers.append(PlaceProviderTimes(
                        provider: (place.provider ?? "").lowercased(), displayName: name,
                        logoAssetName: ReservationLink.providerLogoAssetName(place.provider),
                        slots: visible, bookingURL: place.bookingDestination))
                }
            case .error, .unknown:
                anyFailed = true
            }
        }
        if !providers.isEmpty { return .times(providers) }
        if anyFailed { return .failed }
        return hadPastTimes ? .passed : .none
    }
}
