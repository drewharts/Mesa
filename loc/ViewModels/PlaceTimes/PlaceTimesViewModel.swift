//
//  PlaceTimesViewModel.swift
//  loc
//
//  SMART ViewModel for the reservation times on place detail: for a place with a Resy or OpenTable
//  entry it fetches tonight's times for 2 people on its own, lets the user change the party size and day
//  in place, and hands a tapped time off to the provider's booking page (nothing is booked in the app).
//  A place with no supported provider fetches nothing and the section stays hidden.
//

import Foundation
import UIKit

@MainActor
final class PlaceTimesViewModel: ObservableObject {
    /// What the section shows.
    enum Phase: Equatable {
        /// Nothing: no supported provider, or the backend does not offer per-place times.
        case hidden
        /// Fetching; the section shows shimmer chips, no text.
        case loading
        case times([PlaceProviderTimes])
        /// Today only: every time has already started.
        case passed
        /// No tables for this party and day.
        case none
        /// A provider could not be checked; the section offers Retry.
        case failed
    }

    @Published private(set) var selection: PlaceTimesSelection
    @Published private(set) var phase: Phase = .hidden

    private let store: PlaceTimesStore
    private let now: () -> Date
    private let calendar: Calendar
    private let venueTimeZone: (String) -> TimeZone?
    private var placeId: String?
    private var loadToken = UUID()
    /// The in-place re-fetch started by the last change (tests await it).
    private(set) var loadTask: Task<Void, Never>?

    /// Creates the view model; the clock, calendar and venue time zone lookup are injectable for tests.
    init(store: PlaceTimesStore = .shared, now: @escaping () -> Date = Date.init, calendar: Calendar = .current,
         venueTimeZone: @escaping (String) -> TimeZone? = { PlaceTimeZoneCache.shared.timeZone(for: $0) }) {
        self.store = store
        self.now = now
        self.calendar = calendar
        self.venueTimeZone = venueTimeZone
        self.selection = PlaceTimesSelection.tonight(now: now(), calendar: calendar)
    }

    // MARK: - Derived State

    /// True when the section has anything to show.
    var isVisible: Bool { phase != .hidden }

    /// The days the date menu offers.
    var dayOptions: [Date] { PlaceTimesSelection.days(from: now(), calendar: calendar) }

    /// Menu title for a day: "Today", "Tomorrow", "Fri, Dec 4".
    func dayLabel(_ day: Date) -> String {
        PlaceTimesSelection.dayLabel(day, now: now(), calendar: calendar)
    }

    /// The text for the date menu's current choice.
    var selectedDayLabel: String { dayLabel(selection.day) }

    /// The text for the party menu's current choice.
    var selectedPartyLabel: String { PlaceTimesSelection.partyLabel(selection.partySize) }

    /// The plain empty-state line for `.passed` and `.none`.
    var emptyText: String {
        let today = selection.isToday(now: now(), calendar: calendar)
        switch phase {
        case .passed:
            return "Tonight's times have all passed."
        case .none:
            return today
                ? "No tables left tonight for \(selection.partySize)."
                : "No tables for \(selection.partySize) on \(selectedDayLabel)."
        default:
            return ""
        }
    }

    /// True when "See tomorrow" is offered (the empty state is for today).
    var offersTomorrow: Bool {
        (phase == .passed || phase == .none) && selection.isToday(now: now(), calendar: calendar)
    }

    /// True for the providers whose times Mesa can show inline.
    static func supportsInlineTimes(provider: String?) -> Bool {
        PlaceTimesOutcome.supportsInlineTimes(provider: provider)
    }

    // MARK: - Loading

    /// Starts for a place once its reservation link is known: defaults to 2 people tonight on a new place,
    /// fetches only when the link's provider is Resy or OpenTable, and hides the section otherwise.
    func begin(placeId newPlaceId: String, provider: String?) async {
        if newPlaceId != placeId {
            placeId = newPlaceId
            selection = PlaceTimesSelection.tonight(now: now(), calendar: calendar)
        }
        guard !newPlaceId.isEmpty, Self.supportsInlineTimes(provider: provider) else {
            loadToken = UUID()
            phase = .hidden
            return
        }
        await load(forceRefresh: false)
    }

    /// Fetches the selection's times and applies them unless a newer request has started.
    private func load(forceRefresh: Bool) async {
        guard let placeId else { return }
        let token = UUID()
        loadToken = token
        let requested = selection
        guard await store.isOffered else {
            phase = .hidden
            return
        }
        phase = .loading
        do {
            let response = try await store.times(placeId: placeId, selection: requested, forceRefresh: forceRefresh)
            guard token == loadToken else { return }
            apply(PlaceTimesOutcome.make(from: response, selection: requested, now: now(), calendar: calendar,
                                         venueTimeZone: venueTimeZone(placeId)))
        } catch {
            guard token == loadToken else { return }
            let unavailable = (error as? TableAvailabilityError) == .unavailable
            phase = unavailable ? .hidden : .failed
        }
    }

    /// Maps an outcome to the phase.
    private func apply(_ outcome: PlaceTimesOutcome) {
        switch outcome {
        case .times(let providers): phase = .times(providers)
        case .passed: phase = .passed
        case .none: phase = .none
        case .failed: phase = .failed
        case .unsupported: phase = .hidden
        }
    }

    /// Re-fetches for the current selection in the background.
    private func reload(forceRefresh: Bool) {
        loadTask?.cancel()
        loadTask = Task { [weak self] in
            await self?.load(forceRefresh: forceRefresh)
        }
    }

    // MARK: - Changes

    /// Changes the party size (1-8) and re-fetches in place.
    func setPartySize(_ size: Int) {
        let updated = selection.with(partySize: size, calendar: calendar)
        guard updated != selection else { return }
        selection = updated
        reload(forceRefresh: false)
    }

    /// Changes the day and re-fetches in place.
    func setDay(_ day: Date) {
        let updated = selection.with(day: day, calendar: calendar)
        guard updated != selection else { return }
        selection = updated
        reload(forceRefresh: false)
    }

    /// Moves to the day after the selected one (the "See tomorrow" action).
    func showTomorrow() {
        selection = selection.nextDay(calendar: calendar)
        reload(forceRefresh: false)
    }

    /// Tries again after a failure, ignoring a cached failure.
    func retry() {
        reload(forceRefresh: true)
    }

    // MARK: - Booking

    /// Opens the provider's booking page: its app via universal link when installed, otherwise Safari.
    func openBooking(_ times: PlaceProviderTimes) {
        Analytics.track(.reservationTapped, ["provider": times.provider, "source": "inline_times"])
        guard let url = times.bookingURL else { return }
        UIApplication.shared.open(url, options: [.universalLinksOnly: true]) { opened in
            guard !opened else { return }
            UIApplication.shared.open(url)
        }
    }
}
