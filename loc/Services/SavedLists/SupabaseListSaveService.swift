//
//  SupabaseListSaveService.swift
//  loc
//
//  Saved lists backed by the `list_saves` table (supabase/migrations/20261130120000_list_saves.sql).
//  RLS limits every read and write to the caller's own rows; `user_id` defaults to app_uid() on insert,
//  so the client never sends it. Saved lists are read through place_lists RLS, so a list that went
//  private (or was deleted) simply drops out.
//

import Foundation
import Supabase

/// `list_saves` reads and writes through the shared Supabase client.
@MainActor
final class SupabaseListSaveService: ListSaveServicing {
    private let supabase = SupabaseManager.shared

    private struct SaveRow: Decodable {
        let list_id: String
    }

    private struct InsertRow: Encodable {
        let list_id: String
    }

    /// Fetches saved list ids (newest first), then the live lists and their creators.
    func fetchSavedLists() async throws -> [LightweightPlaceList] {
        let rows: [SaveRow] = try await supabase.client
            .from("list_saves")
            .select("list_id")
            .order("created_at", ascending: false)
            .execute()
            .value
        let ids: [String] = rows.map(\.list_id)
        guard !ids.isEmpty else { return [] }

        let explore = ExploreListsService.shared
        let lists: [ExploreList] = await explore.fetchLists(ids: ids, includeEmpty: true)
        let owners: [String: ExploreListOwner] = await explore.fetchOwners(ids: Array(Set(lists.map(\.ownerId))))
        let byId: [String: ExploreList] = Dictionary(
            lists.map { ($0.id.lowercased(), $0) },
            uniquingKeysWith: { first, _ in first }
        )
        return ids.compactMap { id -> LightweightPlaceList? in
            guard var list = byId[id.lowercased()] else { return nil }
            if let owner = owners[list.ownerId] {
                list.ownerName = owner.name
                list.ownerPhotoURL = owner.photoURL
            }
            return LightweightPlaceList.saved(from: list)
        }
    }

    /// Inserts a save row; a duplicate save (already saved) counts as success.
    func save(listId: String) async throws {
        do {
            try await supabase.client
                .from("list_saves")
                .insert(InsertRow(list_id: listId))
                .execute()
        } catch {
            if Self.isDuplicate(error) { return }
            throw error
        }
    }

    /// Deletes the caller's save row for this list (RLS scopes the delete to the caller).
    func unsave(listId: String) async throws {
        try await supabase.client
            .from("list_saves")
            .delete()
            .eq("list_id", value: listId)
            .execute()
    }

    /// True for a unique-violation error (the list was already saved).
    private static func isDuplicate(_ error: Error) -> Bool {
        let text = String(describing: error)
        return text.contains("23505") || text.localizedCaseInsensitiveContains("duplicate key")
    }
}
