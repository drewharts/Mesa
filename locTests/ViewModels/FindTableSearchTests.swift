//
//  FindTableSearchTests.swift
//  locTests
//
//  Find a table retries 429s, finishes a 458-place list in 4 requests, and never lets a
//  partial search read as a complete Resy count.
//

import XCTest
@testable import loc

private final class ScriptedAvailabilityService: TableAvailabilityFetching, @unchecked Sendable {
    struct Call {
        let placeIds: [String]
    }

    private let lock = NSLock()
    private var _calls: [Call] = []
    var calls: [Call] {
        lock.lock(); defer { lock.unlock() }
        return _calls
    }

    /// Remaining outcomes for each chunk (keyed by its first id). Empty array means success.
    var outcomes: [String: [Result<TableAvailabilityResponse, TableAvailabilityError>]] = [:]
    var defaultSuccessChecked: Int? = nil

    /// Sync so NSLock is not used from an async context (Swift 6).
    private func nextOutcome(ids: [String]) -> Result<TableAvailabilityResponse, TableAvailabilityError>? {
        lock.lock()
        defer { lock.unlock() }
        _calls.append(Call(placeIds: ids))
        let key = ids.first ?? ""
        var remaining = outcomes[key] ?? []
        let next = remaining.isEmpty ? nil : remaining.removeFirst()
        outcomes[key] = remaining
        return next
    }

    func search(listId: String, request: TableAvailabilityRequest) async throws -> TableAvailabilityResponse {
        let ids = request.placeIds ?? []
        if let next = nextOutcome(ids: ids) {
            return try next.get()
        }
        let checked = defaultSuccessChecked ?? ids.count
        return TableAvailabilityResponse(checked: checked, places: [])
    }
}

@MainActor
final class FindTableSearchTests: XCTestCase {

    private func viewModel(_ service: ScriptedAvailabilityService) -> FindTableViewModel {
        FindTableViewModel(service: service, cache: TableAvailabilityCache(), sleep: { _ in })
    }

    private func search(_ viewModel: FindTableViewModel, ids: [String], listId: String = "list") async {
        viewModel.search(listId: listId, scope: TableSearchScope(placeIds: ids, label: nil))
        let deadline = Date().addingTimeInterval(2)
        while viewModel.isLoading || viewModel.isStreaming, Date() < deadline {
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }

    private func ids(_ count: Int) -> [String] { (0..<count).map { String(format: "p%03d", $0) } }

    // MARK: - Retry

    func testRetriesRateLimitedChunkAndCompletes() async {
        let service = ScriptedAvailabilityService()
        let places = ids(20)
        service.outcomes[places[0]] = [.failure(.rateLimited(retryAfter: 0))]
        let viewModel = viewModel(service)
        await search(viewModel, ids: places)

        guard case .results(let results) = viewModel.state else {
            return XCTFail("expected results, got \(viewModel.state)")
        }
        XCTAssertTrue(results.isComplete)
        XCTAssertEqual(results.failedChunks, 0)
        XCTAssertEqual(service.calls.count, 2, "one 429 then a retry on the single chunk")
        XCTAssertEqual(Set(service.calls.flatMap(\.placeIds)), Set(places))
        XCTAssertFalse((viewModel.resultsSummary ?? "").contains("could not be checked")
                       || (viewModel.resultsSummary ?? "").localizedCaseInsensitiveContains("couldn't check"))
    }

    func testRetriesTransientErrorThenSucceeds() async {
        let service = ScriptedAvailabilityService()
        let places = ids(10)
        service.outcomes[places[0]] = [.failure(.transient)]
        let viewModel = viewModel(service)
        await search(viewModel, ids: places)
        guard case .results(let results) = viewModel.state else {
            return XCTFail("expected results, got \(viewModel.state)")
        }
        XCTAssertEqual(results.failedChunks, 0)
        XCTAssertEqual(service.calls.count, 2)
    }

    // MARK: - 458-place list

    func testFourHundredFiftyEightPlacesCompleteInFourChunks() async {
        let service = ScriptedAvailabilityService()
        service.defaultSuccessChecked = 1
        let viewModel = viewModel(service)
        let places = ids(458)
        await search(viewModel, ids: places)

        guard case .results(let results) = viewModel.state else {
            return XCTFail("expected results, got \(viewModel.state)")
        }
        XCTAssertTrue(results.isComplete)
        XCTAssertEqual(results.failedChunks, 0)
        XCTAssertEqual(results.checkedOnProvider, 4, "one Resy hit recorded per successful chunk")
        XCTAssertEqual(service.calls.count, 4)
        XCTAssertEqual(service.calls.map { $0.placeIds.count }, [150, 150, 150, 8])
        XCTAssertEqual(Set(service.calls.flatMap(\.placeIds)), Set(places))
        XCTAssertEqual(viewModel.resultsSummary, "Checked 4 places on Resy · 0 have tables")
        XCTAssertFalse(viewModel.showsSearchShimmer)
    }

    // MARK: - Partial copy

    func testPartialResultsCopyDoesNotReadAsATotal() async {
        let service = ScriptedAvailabilityService()
        let places = ids(300)
        // Two chunks of 150; the second is a non-retryable failure.
        service.outcomes[places[150]] = [.failure(.failed)]
        service.defaultSuccessChecked = 29
        let viewModel = viewModel(service)
        await search(viewModel, ids: places)

        guard case .results(let results) = viewModel.state else {
            return XCTFail("expected results, got \(viewModel.state)")
        }
        XCTAssertTrue(results.isComplete)
        XCTAssertEqual(results.failedChunks, 1)
        XCTAssertEqual(results.checkedOnProvider, 29)
        let summary = viewModel.resultsSummary ?? ""
        XCTAssertTrue(summary.localizedCaseInsensitiveContains("couldn't check every place")
                      || summary.localizedCaseInsensitiveContains("could not check every place"),
                      "partial copy should say the search was incomplete: \(summary)")
        XCTAssertTrue(summary.contains("29"), "still reports how many were checked: \(summary)")
        // Must not look like a complete "Checked 29 places on Resy" total.
        XCTAssertFalse(summary.hasPrefix("Checked 29 places on Resy"), "partial search must not read as a total: \(summary)")
    }


    func testResultsSummaryIsNilWhileSearchIsRunning() async {
        let hanging = HangingAvailabilityService()
        let viewModel = FindTableViewModel(service: hanging, cache: TableAvailabilityCache(), sleep: { _ in })
        viewModel.search(listId: "list", scope: TableSearchScope(placeIds: ids(10), label: nil))
        let deadline = Date().addingTimeInterval(1)
        while !hanging.hasStarted, Date() < deadline {
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
        XCTAssertTrue(hanging.hasStarted)
        XCTAssertTrue(viewModel.showsSearchShimmer)
        XCTAssertNil(viewModel.resultsSummary, "no checking/checked sentence while the search is running")
        hanging.allow = true
        let done = Date().addingTimeInterval(2)
        while viewModel.isLoading || viewModel.isStreaming, Date() < done {
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
        XCTAssertFalse(viewModel.showsSearchShimmer)
        XCTAssertNotNil(viewModel.resultsSummary)
    }
}

/// Holds the first search until `allow` is set so the in-flight UI can be asserted.
private final class HangingAvailabilityService: TableAvailabilityFetching, @unchecked Sendable {
    private let lock = NSLock()
    private var started = false
    private var released = false

    var hasStarted: Bool {
        lock.lock(); defer { lock.unlock() }
        return started
    }

    var allow: Bool {
        get { lock.lock(); defer { lock.unlock() }; return released }
        set { lock.lock(); released = newValue; lock.unlock() }
    }

    private func markStarted() {
        lock.lock(); started = true; lock.unlock()
    }

    func search(listId: String, request: TableAvailabilityRequest) async throws -> TableAvailabilityResponse {
        markStarted()
        while !allow && !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        return TableAvailabilityResponse(checked: 0, places: [])
    }
}
