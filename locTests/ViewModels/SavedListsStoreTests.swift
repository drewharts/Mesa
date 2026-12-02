//
//  SavedListsStoreTests.swift
//  locTests
//
//  Saved lists: availability gate, optimistic save/unsave with rollback, id casing, and the profile record.
//

import XCTest
@testable import loc

@MainActor
final class SavedListsStoreTests: XCTestCase {

    // MARK: - Mock

    /// In-memory `list_saves` that can be told to fail.
    @MainActor
    private final class MockListSaveService: ListSaveServicing {
        var stored: [LightweightPlaceList] = []
        var failFetch = false
        var failWrites = false
        private(set) var saveCalls: [String] = []
        private(set) var unsaveCalls: [String] = []

        func fetchSavedLists() async throws -> [LightweightPlaceList] {
            if failFetch { throw URLError(.badServerResponse) }
            return stored
        }

        func save(listId: String) async throws {
            saveCalls.append(listId)
            if failWrites { throw URLError(.notConnectedToInternet) }
        }

        func unsave(listId: String) async throws {
            unsaveCalls.append(listId)
            if failWrites { throw URLError(.notConnectedToInternet) }
        }
    }

    // MARK: - Helpers

    private func makeList(id: String, name: String = "Hardest Tables in NYC") -> LightweightPlaceList {
        LightweightPlaceList(
            list_id: id, name: name, is_public: true, image: nil, created_at: nil,
            updated_at: nil, distance_meters: nil, place_count: 75, city: "New York",
            owner_name: "Mesa Team", is_saved: true
        )
    }

    private func makeExploreList() -> ExploreList {
        ExploreList(
            id: "389894c6-3ee7-49d1-8d10-86dcae238b7d", name: "Hardest Tables in NYC", city: "New York",
            imageURL: nil, ownerId: "owner-1", placeCount: 75, createdAt: nil, updatedAt: nil,
            latitude: 40.73, longitude: -73.99, ownerName: "Mesa Team", ownerPhotoURL: "https://example.com/a.jpg"
        )
    }

    // MARK: - Availability

    func testUnavailableUntilFetchSucceeds_SaveIsRefused() async {
        let service = MockListSaveService()
        service.failFetch = true
        let store = SavedListsStore(service: service)
        await store.refresh()
        XCTAssertFalse(store.isAvailable, "Missing table / offline must keep the Save button hidden")
        let saved = await store.save(makeList(id: "a"))
        XCTAssertFalse(saved)
        XCTAssertTrue(service.saveCalls.isEmpty)
    }

    func testRefreshLoadsSavedListsAndMarksThemSaved() async {
        let service = MockListSaveService()
        var record = makeList(id: "a")
        record.is_saved = nil
        service.stored = [record]
        let store = SavedListsStore(service: service)
        await store.refresh()
        XCTAssertTrue(store.isAvailable)
        XCTAssertEqual(store.savedLists.map(\.list_id), ["a"])
        XCTAssertTrue(store.savedLists[0].isSavedByMe)
    }

    // MARK: - Save / Unsave

    func testSaveInsertsAtFrontAndWrites() async {
        let service = MockListSaveService()
        service.stored = [makeList(id: "old")]
        let store = SavedListsStore(service: service)
        await store.refresh()
        let ok = await store.save(makeList(id: "new"))
        XCTAssertTrue(ok)
        XCTAssertEqual(store.savedLists.map(\.list_id), ["new", "old"])
        XCTAssertEqual(service.saveCalls, ["new"])
        XCTAssertTrue(store.pendingListIds.isEmpty)
    }

    func testSaveFailureRollsBack() async {
        let service = MockListSaveService()
        let store = SavedListsStore(service: service)
        await store.refresh()
        service.failWrites = true
        let ok = await store.save(makeList(id: "a"))
        XCTAssertFalse(ok)
        XCTAssertFalse(store.isSaved("a"))
    }

    func testUnsaveFailureRestoresPosition() async {
        let service = MockListSaveService()
        service.stored = [makeList(id: "a"), makeList(id: "b"), makeList(id: "c")]
        let store = SavedListsStore(service: service)
        await store.refresh()
        service.failWrites = true
        let ok = await store.unsave(listId: "b")
        XCTAssertFalse(ok)
        XCTAssertEqual(store.savedLists.map(\.list_id), ["a", "b", "c"])
    }

    func testToggleSavesThenUnsaves() async {
        let service = MockListSaveService()
        let store = SavedListsStore(service: service)
        await store.refresh()
        let list = makeList(id: "a")
        await store.toggle(list)
        XCTAssertTrue(store.isSaved("a"))
        await store.toggle(list)
        XCTAssertFalse(store.isSaved("a"))
        XCTAssertEqual(service.saveCalls, ["a"])
        XCTAssertEqual(service.unsaveCalls, ["a"])
    }

    func testIdsMatchWithoutCase_UnsaveSendsStoredId() async {
        let service = MockListSaveService()
        service.stored = [makeList(id: "389894C6-3EE7-49D1-8D10-86DCAE238B7D")]
        let store = SavedListsStore(service: service)
        await store.refresh()
        XCTAssertTrue(store.isSaved("389894c6-3ee7-49d1-8d10-86dcae238b7d"))
        await store.unsave(listId: "389894c6-3ee7-49d1-8d10-86dcae238b7d")
        XCTAssertEqual(service.unsaveCalls, ["389894C6-3EE7-49D1-8D10-86DCAE238B7D"])
    }

    func testDoubleSaveIsIgnored() async {
        let service = MockListSaveService()
        let store = SavedListsStore(service: service)
        await store.refresh()
        await store.save(makeList(id: "a"))
        let second = await store.save(makeList(id: "A"))
        XCTAssertFalse(second)
        XCTAssertEqual(store.savedLists.count, 1)
        XCTAssertEqual(service.saveCalls, ["a"])
    }

    func testResetClearsEverything() async {
        let service = MockListSaveService()
        service.stored = [makeList(id: "a")]
        let store = SavedListsStore(service: service)
        await store.refresh()
        store.reset()
        XCTAssertTrue(store.savedLists.isEmpty)
        XCTAssertFalse(store.isAvailable)
    }

    // MARK: - Profile record

    func testSavedRecordKeepsLiveIdAndCreator() {
        let record = LightweightPlaceList.saved(from: makeExploreList())
        XCTAssertEqual(record.list_id, "389894c6-3ee7-49d1-8d10-86dcae238b7d")
        XCTAssertTrue(record.isSavedByMe)
        XCTAssertFalse(record.isSharedWithMe, "A saved list is not a collaboration")
        XCTAssertFalse(record.isCollaborative)
        XCTAssertEqual(record.owner_name, "Mesa Team")
        XCTAssertEqual(record.place_count, 75)
        XCTAssertNotNil(record.averageLocation)
    }

    func testIsSavedRoundTripsThroughCodable() throws {
        let data = try JSONEncoder().encode(makeList(id: "a"))
        let decoded = try JSONDecoder().decode(LightweightPlaceList.self, from: data)
        XCTAssertTrue(decoded.isSavedByMe)
        let legacy = #"{"list_id":"b","name":"Mine","is_public":true}"#.data(using: .utf8)!
        XCTAssertFalse(try JSONDecoder().decode(LightweightPlaceList.self, from: legacy).isSavedByMe)
    }
}
