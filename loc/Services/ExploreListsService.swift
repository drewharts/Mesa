//
//  ExploreListsService.swift
//  loc
//
//  Reads public lists straight from `place_lists` (readable by RLS) for the Explore tab.
//  No RPCs or migrations: counts come from the embedded `place_list_items(count)`.
//

import Foundation
import CoreLocation
import Supabase
import os

@MainActor
final class ExploreListsService {
    static let shared = ExploreListsService()

    private let supabase = SupabaseManager.shared
    private var coverPhotoCache: [String: [String]] = [:]
    private let coverChunkSize = 20
    /// Place rows embedded per list; extra candidates let a collage replace photos that fail to load.
    private static let coversPerList = 8
    /// Lists whose first places have no photos are re-scanned this deep (and at most this many per fetch).
    private let deepCoverScanLimit = 60
    private let deepCoverListCap = 6
    private nonisolated init() {}

    private static let columns = "id, name, image, city, created_at, updated_at, user_id, average_location::text, place_list_items(count)"

    private struct CountRow: Decodable {
        let count: Int
    }

    private struct ListRow: Decodable {
        let id: String
        let name: String
        let image: String?
        let city: String?
        let created_at: String?
        let updated_at: String?
        let user_id: String
        let average_location: String?
        let place_list_items: [CountRow]?
    }

    private struct CoverPlaceRow: Decodable {
        let thumbnail_url: String?
        let photo_urls: [String]?
    }

    private struct CoverItemRow: Decodable {
        let places: CoverPlaceRow?
    }

    private struct CoverListRow: Decodable {
        let id: String
        let place_list_items: [CoverItemRow]?
    }

    private struct ListItemRow: Decodable {
        let list_id: String
    }

    private struct OwnerRow: Decodable {
        let id: String
        let full_name: String?
        let profile_photo_url: String?
    }

    // MARK: - Lists

    /// Fetches the most recently updated public lists that have at least one place.
    func fetchRecentPublicLists(limit: Int) async throws -> [ExploreList] {
        let rows: [ListRow] = try await supabase.client
            .from("place_lists")
            .select(Self.columns)
            .eq("is_public", value: true)
            .order("updated_at", ascending: false)
            .limit(limit)
            .execute()
            .value
        return rows.compactMap { Self.makeList($0) }
    }

    /// Fetches public lists tagged with any of the given raw city names.
    func fetchPublicLists(inCities cityNames: [String], limit: Int) async throws -> [ExploreList] {
        let rows: [ListRow] = try await supabase.client
            .from("place_lists")
            .select(Self.columns)
            .eq("is_public", value: true)
            .in("city", values: cityNames)
            .order("updated_at", ascending: false)
            .limit(limit)
            .execute()
            .value
        return rows.compactMap { Self.makeList($0) }
    }

    /// Fetches specific lists by id (used for featured lists); missing lists are omitted, and so are empty ones unless `includeEmpty`.
    func fetchLists(ids: [String], includeEmpty: Bool = false) async -> [ExploreList] {
        guard !ids.isEmpty else { return [] }
        do {
            let rows: [ListRow] = try await supabase.client
                .from("place_lists")
                .select(Self.columns)
                .in("id", values: Self.idVariants(ids))
                .execute()
                .value
            let lists = rows.compactMap { Self.makeList($0, requireItems: !includeEmpty) }
            if lists.count < Set(ids.map { $0.lowercased() }).count {
                print("⚠️ [ExploreListsService] Lists lookup returned \(lists.count) of \(ids.count) requested ids (\(rows.count) rows)")
            }
            return lists
        } catch {
            print("⚠️ [ExploreListsService] Featured lists lookup failed: \(error)")
            return []
        }
    }

    // MARK: - Cover Photos

    /// Returns the cover photos saved by the previous session (may be stale; revalidated by `fetchCoverPhotos`).
    func persistedSnapshot() -> CoverPhotoSnapshot {
        CoverPhotoStore.shared.load()
    }

    /// Saves this session's cover map together with the order lists appear on screen, for the next launch.
    func persistCovers(displayOrder: [String]) {
        var snapshot = CoverPhotoStore.shared.load()
        snapshot.covers.merge(coverPhotoCache.filter { !$0.value.isEmpty }) { _, fresh in fresh }
        snapshot.displayOrder = displayOrder
        CoverPhotoStore.shared.save(snapshot)
    }

    /// Returns up to `coversPerList` place photo URLs per list (in list order), fetching lists in a few parallel
    /// chunks of one embedded query each and caching results for the session. Failed chunks are omitted.
    func fetchCoverPhotos(listIds: [String]) async -> [String: [String]] {
        let missing = Array(Set(listIds).filter { coverPhotoCache[$0] == nil })
        let signpostId = ImagePerf.signposter.makeSignpostID()
        let state = ImagePerf.signposter.beginInterval("coverFetch", id: signpostId)
        let started = Date()
        let chunks = stride(from: 0, to: missing.count, by: coverChunkSize).map {
            Array(missing[$0..<min($0 + coverChunkSize, missing.count)])
        }
        await withTaskGroup(of: [String: [String]]?.self) { group in
            for chunk in chunks {
                group.addTask { await self.fetchCoverChunk(chunk) }
            }
            for await result in group {
                if let result { coverPhotoCache.merge(result) { _, new in new } }
            }
        }
        ImagePerf.signposter.endInterval("coverFetch", state)
        let elapsed = Int(Date().timeIntervalSince(started) * 1000)
        ImagePerf.logger.info("coverFetch requested=\(listIds.count) fetched=\(missing.count) chunks=\(chunks.count) ms=\(elapsed)")
        return listIds.reduce(into: [:]) { acc, id in
            if let photos = coverPhotoCache[id] { acc[id] = photos }
        }
    }

    /// Fetches each list's first places with their photos in one query (embedded rows limited per list); nil when it fails.
    private func fetchCoverChunk(_ ids: [String]) async -> [String: [String]]? {
        do {
            let rows: [CoverListRow] = try await supabase.client
                .from("place_lists")
                .select("id, place_list_items(sort_order, places(thumbnail_url, photo_urls))")
                .in("id", values: Self.idVariants(ids))
                .order("sort_order", ascending: true, referencedTable: "place_list_items")
                .limit(Self.coversPerList, referencedTable: "place_list_items")
                .execute()
                .value
            var grouped = groupPhotos(rows, for: ids)
            await fillEmptyCovers(&grouped)
            return grouped
        } catch {
            print("⚠️ [ExploreListsService] Cover photo lookup failed: \(error)")
            return nil
        }
    }

    /// Re-queries lists whose first few places had no usable photo, scanning deeper into each list (capped per call).
    private func fillEmptyCovers(_ covers: inout [String: [String]]) async {
        let empty = covers.filter { $0.value.isEmpty }.map(\.key).prefix(deepCoverListCap)
        for id in empty {
            let photos = await fetchDeepCover(listId: id)
            if !photos.isEmpty { covers[id] = photos }
        }
    }

    /// Fetches photos from up to `deepCoverScanLimit` places of one list; empty when the lookup fails or no place has a photo.
    private func fetchDeepCover(listId: String) async -> [String] {
        do {
            let rows: [CoverItemRow] = try await supabase.client
                .from("place_list_items")
                .select("places(thumbnail_url, photo_urls)")
                .in("list_id", values: Self.idVariants([listId]))
                .order("sort_order", ascending: true)
                .limit(deepCoverScanLimit)
                .execute()
                .value
            return Self.distinctPhotos(rows)
        } catch {
            print("⚠️ [ExploreListsService] Deep cover lookup failed for \(listId): \(error)")
            return []
        }
    }

    /// Collects one distinct photo per place for each list, keeping list order; lists without photos map to [].
    private func groupPhotos(_ rows: [CoverListRow], for ids: [String]) -> [String: [String]] {
        var result = Dictionary(uniqueKeysWithValues: ids.map { ($0, [String]()) })
        let requested = Dictionary(ids.map { ($0.lowercased(), $0) }, uniquingKeysWith: { first, _ in first })
        for row in rows {
            let key = requested[row.id.lowercased()] ?? row.id
            result[key] = Self.distinctPhotos(row.place_list_items ?? [])
        }
        return result
    }

    /// Returns one distinct best photo per place, in order, capped at `coversPerList`.
    private static func distinctPhotos(_ items: [CoverItemRow]) -> [String] {
        var seen = Set<String>()
        let photos = items.compactMap { $0.places.flatMap(bestPhoto) }.filter { seen.insert($0).inserted }
        return Array(photos.prefix(coversPerList))
    }

    /// Picks a place's most durable valid photo URL (stored images before expiring Google links).
    private static func bestPhoto(_ place: CoverPlaceRow) -> String? {
        let all = ([place.thumbnail_url] + (place.photo_urls ?? []).prefix(4).map { Optional($0) })
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { URL(string: $0) != nil }
        return ImageLoadingUtility.rankedPhotoURLs(all).first
    }

    // MARK: - Reservations

    /// Returns whether at least one place in the list has a Resy venue or an OpenTable restaurant; nil when the
    /// lookup fails. Resy is checked first; OpenTable only when the list has no Resy place.
    func listHasReservablePlaces(listId: String) async -> Bool? {
        do {
            if try await listHasPlace(listId: listId, withNonNull: "resy_venue_id") { return true }
        } catch {
            print("⚠️ [ExploreListsService] Resy lookup failed for \(listId): \(error)")
            return nil
        }
        do {
            return try await listHasPlace(listId: listId, withNonNull: "opentable_rid")
        } catch {
            // An OpenTable lookup failure must not hide a list that worked before OpenTable existed.
            print("⚠️ [ExploreListsService] OpenTable lookup failed for \(listId): \(error)")
            return false
        }
    }

    /// True when some place in the list has a non-null `places.<column>`.
    private func listHasPlace(listId: String, withNonNull column: String) async throws -> Bool {
        let rows: [ListItemRow] = try await supabase.client
            .from("place_list_items")
            .select("list_id, places!inner(\(column))")
            .in("list_id", values: Self.idVariants([listId]))
            .filter("places.\(column)", operator: "not.is", value: "null")
            .limit(1)
            .execute()
            .value
        return !rows.isEmpty
    }

    // MARK: - Owners

    /// Fetches display names and photos for the given owner ids in one query; failures yield an empty map.
    func fetchOwners(ids: [String]) async -> [String: ExploreListOwner] {
        guard !ids.isEmpty else { return [:] }
        do {
            let rows: [OwnerRow] = try await supabase.client
                .from("users")
                .select("id, full_name, profile_photo_url")
                .in("id", values: ids)
                .execute()
                .value
            return Dictionary(rows.map { row in
                (row.id, ExploreListOwner(name: row.full_name ?? "", photoURL: row.profile_photo_url))
            }, uniquingKeysWith: { first, _ in first })
        } catch {
            print("⚠️ [ExploreListsService] Owner lookup failed: \(error)")
            return [:]
        }
    }

    /// Returns the ids of users the given user follows; failures yield an empty set.
    func fetchFollowedUserIds(userId: String) async -> Set<String> {
        do {
            return Set(try await SupabaseUserService.shared.fetchFollowingUserIds(userId: userId))
        } catch {
            print("⚠️ [ExploreListsService] Following lookup failed: \(error)")
            return []
        }
    }

    // MARK: - Mapping

    /// Returns each id in lowercase and uppercase, since `place_lists.id` is text and stored in whichever case the client wrote.
    private static func idVariants(_ ids: [String]) -> [String] {
        Array(Set(ids.flatMap { [$0.lowercased(), $0.uppercased()] }))
    }

    /// Maps a database row to an ExploreList, dropping empty lists.
    private static func makeList(_ row: ListRow, requireItems: Bool = true) -> ExploreList? {
        let placeCount = row.place_list_items?.first?.count ?? 0
        guard placeCount > 0 || !requireItems else { return nil }
        let coordinate = LightweightPlaceList(
            list_id: row.id, name: row.name, is_public: true, image: nil,
            created_at: nil, updated_at: nil, distance_meters: nil,
            place_count: placeCount, city: row.city, average_location_raw: row.average_location
        ).averageLocation
        return ExploreList(
            id: row.id,
            name: row.name,
            city: row.city,
            imageURL: ListCoverImageResolver.customCoverURL(row.image),
            ownerId: row.user_id,
            placeCount: placeCount,
            createdAt: row.created_at,
            updatedAt: row.updated_at,
            latitude: coordinate?.latitude,
            longitude: coordinate?.longitude
        )
    }
}
