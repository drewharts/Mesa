//
//  SavedListsStore.swift
//  loc
//
//  Single source of truth for the lists the signed-in user saved from other creators.
//  Explore's list header reads `isSaved` / calls `toggle`; the profile's lists section merges `savedLists`.
//  Saves are optimistic and roll back on failure. `isAvailable` stays false until one fetch succeeds,
//  so the Save button stays hidden if the `list_saves` table is missing (migration not applied) or offline.
//

import Foundation

/// Saved lists for the signed-in user, shared by Explore and Profile.
@MainActor
final class SavedListsStore: ObservableObject {
    static let shared: SavedListsStore = {
        #if DEBUG
        if ScreenshotMode.isActive { return SavedListsStore(service: ScreenshotListSaveService()) }
        #endif
        return SavedListsStore(service: SupabaseListSaveService())
    }()

    /// Saved lists, newest save first.
    @Published private(set) var savedLists: [LightweightPlaceList] = []
    /// True once the backend answered a fetch, i.e. saving is supported for this user.
    @Published private(set) var isAvailable = false
    /// Lists with a save/unsave request in flight (taps on them are ignored).
    @Published private(set) var pendingListIds: Set<String> = []

    private let service: ListSaveServicing
    private var hasLoaded = false
    private var refreshTask: Task<Void, Never>?

    /// Creates a store over a backend service (tests pass a mock).
    init(service: ListSaveServicing) {
        self.service = service
    }

    // MARK: - Reading

    /// True when the list (any id casing) is saved.
    func isSaved(_ listId: String) -> Bool {
        savedLists.contains { Self.sameId($0.list_id, listId) }
    }

    /// Fetches saved lists from the backend; on failure keeps what it had (and stays unavailable if never loaded).
    func refresh() async {
        if let refreshTask {
            await refreshTask.value
            return
        }
        let task = Task { [weak self] in
            guard let self else { return }
            do {
                let lists = try await self.service.fetchSavedLists()
                self.applyFetched(lists)
            } catch {
                print("⚠️ [SavedListsStore] Saved lists fetch failed: \(error.localizedDescription)")
            }
        }
        refreshTask = task
        await task.value
        refreshTask = nil
    }

    /// Fetches once per session (Explore calls this before showing the Save button).
    func refreshIfNeeded() async {
        guard !hasLoaded else { return }
        await refresh()
    }

    // MARK: - Writing

    /// Saves the list if unsaved, else unsaves it. Returns false when the request failed (state rolled back).
    @discardableResult
    func toggle(_ list: LightweightPlaceList) async -> Bool {
        if isSaved(list.list_id) {
            return await unsave(listId: list.list_id)
        }
        return await save(list)
    }

    /// Optimistically adds the list to the front, then writes; removes it again on failure.
    @discardableResult
    func save(_ list: LightweightPlaceList) async -> Bool {
        guard isAvailable, !isPending(list.list_id), !isSaved(list.list_id) else { return false }
        var record = list
        record.is_saved = true
        savedLists.insert(record, at: 0)
        pendingListIds.insert(list.list_id)
        defer { pendingListIds.remove(list.list_id) }
        do {
            try await service.save(listId: list.list_id)
            return true
        } catch {
            print("⚠️ [SavedListsStore] Save failed: \(error.localizedDescription)")
            savedLists.removeAll { Self.sameId($0.list_id, list.list_id) }
            return false
        }
    }

    /// Optimistically removes the list, then deletes the save; restores it at its old position on failure.
    @discardableResult
    func unsave(listId: String) async -> Bool {
        guard !isPending(listId),
              let index = savedLists.firstIndex(where: { Self.sameId($0.list_id, listId) }) else { return false }
        let removed = savedLists.remove(at: index)
        pendingListIds.insert(listId)
        defer { pendingListIds.remove(listId) }
        do {
            try await service.unsave(listId: removed.list_id)
            return true
        } catch {
            print("⚠️ [SavedListsStore] Unsave failed: \(error.localizedDescription)")
            savedLists.insert(removed, at: min(index, savedLists.count))
            return false
        }
    }

    /// Clears everything on sign-out so the next account starts fresh.
    func reset() {
        refreshTask?.cancel()
        refreshTask = nil
        savedLists = []
        pendingListIds = []
        isAvailable = false
        hasLoaded = false
    }

    // MARK: - Private

    /// Stores a successful fetch, keeping any save that is still in flight.
    private func applyFetched(_ lists: [LightweightPlaceList]) {
        let inFlight = savedLists.filter { saved in
            pendingListIds.contains { Self.sameId($0, saved.list_id) } && !lists.contains { Self.sameId($0.list_id, saved.list_id) }
        }
        savedLists = inFlight + lists.map { list in
            var record = list
            record.is_saved = true
            return record
        }
        isAvailable = true
        hasLoaded = true
    }

    /// True while a request for this list is running.
    private func isPending(_ listId: String) -> Bool {
        pendingListIds.contains { Self.sameId($0, listId) }
    }

    /// List ids are text in mixed case; compare without case.
    private static func sameId(_ lhs: String, _ rhs: String) -> Bool {
        lhs.caseInsensitiveCompare(rhs) == .orderedSame
    }
}
