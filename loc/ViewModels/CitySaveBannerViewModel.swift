//
//  CitySaveBannerViewModel.swift
//  loc
//
//  ViewModel for the "Added to {City}" banner shown after a one-tap save or an import.
//  Single Responsibility: runs the city-list save and owns the banner text and its auto-dismiss.
//  The banner and in-flight flag are set synchronously on tap so the user sees feedback
//  immediately; the network work runs after, and a failure rolls the banner back.
//

import Foundation

@MainActor
final class CitySaveBannerViewModel: ObservableObject {
    @Published private(set) var message: String?
    /// True when the banner reports a failed save (shown without the "Change" action).
    @Published private(set) var isError = false
    /// True while a save is in flight. Callers should ignore further taps until this is false.
    @Published private(set) var isSaving = false
    /// The places the banner refers to; "Change" targets exactly these.
    private(set) var savedPlaces: [DetailPlace] = []
    private var dismissTask: Task<Void, Never>?
    /// True after `save` has started the persist step, so a second `save` call for the
    /// already-begun attempt is ignored instead of running `perform` twice.
    private var isPersisting = false

    /// Marks a save in flight and shows the optimistic banner immediately.
    /// Returns false if a save is already running or there is nothing to save, so callers
    /// can ignore a double tap before scheduling the async work.
    @discardableResult
    func beginSave(_ places: [DetailPlace]) -> Bool {
        guard !isSaving else { return false }
        let fresh = Self.placesToSave(places)
        guard !fresh.isEmpty else { return false }
        isSaving = true
        savedPlaces = fresh
        show(Self.optimisticMessage(for: fresh), isError: false)
        return true
    }

    /// Saves the places into their city lists and shows the banner immediately.
    /// Returns true if any place was saved. A second call while a save is in flight is ignored
    /// and returns false without changing the banner or starting another save, unless `beginSave`
    /// already started this same save.
    @discardableResult
    func save(_ places: [DetailPlace], profile: ProfileViewModel, userSession: UserSession) async -> Bool {
        await save(places) { unsaved in
            await CitySaveViewModel(profile: profile, userSession: userSession).save(unsaved)
        }
    }

    /// Same as `save(_:profile:userSession:)`, with the persist step injectable for tests.
    @discardableResult
    func save(
        _ places: [DetailPlace],
        perform: ([DetailPlace]) async -> CitySaveSummary
    ) async -> Bool {
        if !isSaving {
            guard beginSave(places) else { return false }
        }
        guard !isPersisting else { return false }
        let fresh = savedPlaces
        guard !fresh.isEmpty else {
            isSaving = false
            return false
        }

        isPersisting = true
        let summary = await perform(fresh)
        isPersisting = false
        isSaving = false
        guard let text = summary.message else {
            show("Couldn't save. Try again.", isError: true)
            return false
        }
        savedPlaces = fresh
        show(text, isError: false)
        return true
    }

    /// Places that should be saved, including unresolved (placeholder-id) search results.
    /// Those are resolved during the save so a just-opened place can be added immediately.
    static func placesToSave(_ places: [DetailPlace]) -> [DetailPlace] {
        let resolved = ImportAutoSave.placesToSave(from: places, alreadySaved: [])
        let unresolved = places.filter { PlaceIdGuard.isPlaceholder($0.id.uuidString) }
        return resolved + unresolved
    }

    /// Banner text shown the moment the user taps, using only city data already on the place.
    static func optimisticMessage(for places: [DetailPlace]) -> String {
        let name = optimisticListName(for: places)
        if places.count <= 1 {
            return "Added to \(name)"
        }
        return "Added \(places.count) places to \(name)"
    }

    /// Best-effort city list name from fields already on the places; "Saved" when none is known yet.
    static func optimisticListName(for places: [DetailPlace]) -> String {
        for place in places {
            if let city = CityListMatcher.cityName(storedCity: place.city, address: place.address) {
                return city
            }
        }
        return CityListMatcher.fallbackListName
    }

    /// Hides the banner.
    func dismiss() {
        dismissTask?.cancel()
        message = nil
    }

    /// Shows banner text and hides it automatically after a few seconds.
    private func show(_ text: String, isError: Bool) {
        self.isError = isError
        message = text
        dismissTask?.cancel()
        dismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled else { return }
            self?.message = nil
        }
    }
}
