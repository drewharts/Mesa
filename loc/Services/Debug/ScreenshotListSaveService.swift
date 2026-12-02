//
//  ScreenshotListSaveService.swift
//  loc
//
//  DEBUG/screenshot-only stand-in for `list_saves`: keeps saves in memory so the harness can tap Save
//  without writing to production (and before the migration exists). Not compiled into Release.
//

import Foundation

#if DEBUG
/// In-memory saved lists for screenshot runs.
@MainActor
final class ScreenshotListSaveService: ListSaveServicing {
    private var ids: [String] = []

    /// Returns the lists saved in this run, resolved live from place_lists (read-only).
    func fetchSavedLists() async throws -> [LightweightPlaceList] {
        guard !ids.isEmpty else { return [] }
        let explore = ExploreListsService.shared
        let lists = await explore.fetchLists(ids: ids, includeEmpty: true)
        let owners = await explore.fetchOwners(ids: Array(Set(lists.map(\.ownerId))))
        return lists.map { list in
            var list = list
            if let owner = owners[list.ownerId] {
                list.ownerName = owner.name
                list.ownerPhotoURL = owner.photoURL
            }
            return LightweightPlaceList.saved(from: list)
        }
    }

    /// Remembers the save in memory only.
    func save(listId: String) async throws {
        ids.removeAll { $0.caseInsensitiveCompare(listId) == .orderedSame }
        ids.insert(listId, at: 0)
    }

    /// Forgets the save.
    func unsave(listId: String) async throws {
        ids.removeAll { $0.caseInsensitiveCompare(listId) == .orderedSame }
    }
}
#endif
