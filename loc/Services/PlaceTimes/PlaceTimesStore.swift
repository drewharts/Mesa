//
//  PlaceTimesStore.swift
//  loc
//
//  Session-wide cache and in-flight de-duplication for place detail reservation times, so opening a place
//  (or flipping the date back and forth) never asks the providers twice for the same place, day and party.
//  Successes are kept for five minutes (the backend caches for seven); failures for thirty seconds, so a
//  reopened sheet does not hammer a provider that just failed, while Retry always goes through.
//  A 404/405/501 is remembered for the session: the backend does not offer the endpoint, so nothing is asked again.
//

import Foundation

actor PlaceTimesStore {
    static let shared = PlaceTimesStore()
    static let successTimeToLive: TimeInterval = 5 * 60
    static let failureTimeToLive: TimeInterval = 30

    /// What identifies one fetch.
    private struct Key: Hashable {
        let placeId: String
        let partySize: Int
        let date: String
    }

    private struct Entry {
        let storedAt: Date
        /// nil records a failure.
        let response: TableAvailabilityResponse?
    }

    private let service: any PlaceTimesFetching
    private let now: @Sendable () -> Date
    private var entries: [Key: Entry] = [:]
    private var inFlight: [Key: Task<TableAvailabilityResponse, Error>] = [:]
    private var unavailable = false

    /// Creates a store over a fetcher; `now` is injectable for tests.
    init(service: any PlaceTimesFetching = PlaceTimesService.shared, now: @escaping @Sendable () -> Date = { Date() }) {
        self.service = service
        self.now = now
    }

    /// False once the backend has said it does not offer per-place times.
    var isOffered: Bool { !unavailable }

    /// The times for a place and selection: from cache, an identical in-flight fetch, or the network.
    /// `forceRefresh` (Retry) ignores a cached failure.
    func times(placeId: String, selection: PlaceTimesSelection, forceRefresh: Bool = false) async throws -> TableAvailabilityResponse {
        if unavailable { throw TableAvailabilityError.unavailable }
        let key = Key(placeId: placeId.lowercased(), partySize: selection.partySize, date: selection.dateString())
        if let entry = entries[key] {
            let age = now().timeIntervalSince(entry.storedAt)
            if let response = entry.response, age <= Self.successTimeToLive { return response }
            if entry.response == nil, age <= Self.failureTimeToLive, !forceRefresh { throw TableAvailabilityError.failed }
            entries[key] = nil
        }
        if let running = inFlight[key] { return try await running.value }

        let service = self.service
        let task = Task { try await service.times(placeId: placeId, selection: selection) }
        inFlight[key] = task
        defer { inFlight[key] = nil }
        do {
            let response = try await task.value
            entries[key] = Entry(storedAt: now(), response: response)
            return response
        } catch {
            if let failure = error as? TableAvailabilityError, failure == .unavailable {
                unavailable = true
            } else {
                entries[key] = Entry(storedAt: now(), response: nil)
            }
            throw error
        }
    }

    /// Forgets everything (tests).
    func removeAll() {
        entries.removeAll()
        unavailable = false
    }
}
