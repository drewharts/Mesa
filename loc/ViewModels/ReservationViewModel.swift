//
//  ReservationViewModel.swift
//  loc
//
//  Lazily loads the reservation link for the place sheet without blocking it.
//

import Foundation
import Supabase

@MainActor
final class ReservationViewModel: ObservableObject {
    @Published private(set) var link: ReservationLink?

    /// In-memory cache per place id; a nil value means "no reservation link" (also cached).
    private static var cache: [String: ReservationLink?] = [:]
    private var loadedPlaceId: String?

    /// The loaded link's provider key, only when the link belongs to `placeId` (never a previous place's link).
    func provider(forPlaceId placeId: String) -> String? {
        loadedPlaceId == placeId ? link?.provider : nil
    }

    // Live tables use the same Resy mapping as the list, even if the website has no booking link
    // or links to another reservation provider.
    @Published private var resyMapping: [String: Bool] = [:]
    private static var resyMappingCache: [String: Bool] = [:]

    private struct ResyMappingRow: Decodable {
        let resy_venue_id: String?
        let resy_url_slug: String?
    }

    func timesProvider(forPlaceId placeId: String) -> String? {
        if resyMapping[placeId] == true { return "resy" }
        return provider(forPlaceId: placeId)
    }

    func loadTimesProvider(placeId: String) async {
        guard !placeId.isEmpty else { return }
        if let cached = Self.resyMappingCache[placeId] {
            resyMapping[placeId] = cached
            return
        }
        do {
            let rows: [ResyMappingRow] = try await SupabaseManager.shared.client
                .from("places")
                .select("resy_venue_id, resy_url_slug")
                .eq("id", value: placeId)
                .limit(1)
                .execute()
                .value
            let row = rows.first
            let mapped = !(row?.resy_venue_id ?? "").isEmpty && !(row?.resy_url_slug ?? "").isEmpty
            Self.resyMappingCache[placeId] = mapped
            resyMapping[placeId] = mapped
        } catch {
            // Keep using the reservation link's provider if this lookup fails.
        }
    }

    /// Loads the reservation link for a place if it is reservable; hides the button on any failure.
    func load(placeId: String, place: DetailPlace?) async {
        guard !placeId.isEmpty, placeId != loadedPlaceId else { return }
        loadedPlaceId = placeId
        link = nil
        guard let place, place.reservable == true || ReservationLink.isReservableCategory(place.categories) else { return }

        if let cached = Self.cache[placeId] {
            link = cached
            return
        }
        let fetched = try? await MesaBackendService.shared.fetchReservation(placeId: placeId)
        guard loadedPlaceId == placeId else { return }
        let usable = fetched?.destinationURL != nil ? fetched : nil
        Self.cache[placeId] = .some(usable)
        link = usable
    }

    /// Records the tap in analytics.
    func trackTap() {
        Analytics.track(.reservationTapped, ["provider": link?.provider ?? "unknown"])
    }
}
