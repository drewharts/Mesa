//
//  ListSaveServicing.swift
//  loc
//
//  What saved-lists needs from the backend: read the user's saved lists, save one, unsave one.
//  The Supabase implementation is SupabaseListSaveService; tests use an in-memory mock.
//

import Foundation

/// Reads and writes the signed-in user's saved (bookmarked) lists made by other people.
@MainActor
protocol ListSaveServicing: AnyObject {
    /// Returns the user's saved lists, newest save first, as live list records (never copies).
    func fetchSavedLists() async throws -> [LightweightPlaceList]
    /// Saves another user's public list to the signed-in user's profile.
    func save(listId: String) async throws
    /// Removes a saved list from the signed-in user's profile (the original list is untouched).
    func unsave(listId: String) async throws
}
