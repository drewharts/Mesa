//
//  FindTableSearchTests.swift
//  locTests
//
//  Find a table retries 429s, finishes a 458-place list in 6 requests, and never lets a
//  partial search read as a complete Resy count.
//

import XCTest
@testable import loc

private actor ScriptedAvailabilityService: TableAvailabilityFetching {
    struct Call {
        let placeIds: [String]
    }

    private var _calls: [Call] = []
    private var outcomes: [String: [Result<TableAvailabilityResponse, TableAvailabilityError>]] = [:]
    private var defaultSuccessChecked: Int?

    var calls: [Call] { _calls }

    func configure(
        outcomes: [String: [Result<TableAvailabilityResponse, TableAvailabilityError>]] = [:],
        defaultSuccessChecked: Int? = nil
    ) {
        self.outcomes = outcomes
        self.defaultSuccessChecked = defaultSuccessChecked
    }

    func search(listId: String, request: TableAvailabilityRequest) async throws -> TableAvailabilityResponse {
        let ids = request.placeIds ?? []
        _calls.append(Call(placeIds: ids))
        let key = ids.first ?? ""
        var remaining = outcomes[key] ?? []
        let next = remaining.isEmpty ? nil : remaining.removeFirst()
        outcomes[key] = remaining
        if let next {
            return try next.get()
        }
        return TableAvailabilityResponse(checked: defaultSuccessChecked ?? ids.count, places: [])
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
        let places = ids(10)
        await service.configure(outcomes: [places[0]: [.failure(.rateLimited(retryAfter: 0))]])
        let viewModel = viewModel(service)
        await search(viewModel, ids: places)

        guard case .results(let results) = viewModel.state else {
            XCTFail("expected results, got \(viewModel.state)")
            return
        }
        XCTAssertTrue(results.isComplete)
        XCTAssertEqual(results.failedChunks, 0)
        let calls = await service.calls
        XCTAssertEqual(calls.count, 2, "one 429 then a retry on the single chunk")
        XCTAssertEqual(Set(calls.flatMap(\.placeIds)), Set(places))
        XCTAssertFalse((viewModel.resultsSummary ?? "").contains("could not be checked")
                       || (viewModel.resultsSummary ?? "").localizedCaseInsensitiveContains("couldn't check"))
    }

    func testRetriesTransientErrorThenSucceeds() async {
        let service = ScriptedAvailabilityService()
        let places = ids(10)
        await service.configure(outcomes: [places[0]: [.failure(.transient)]])
        let viewModel = viewModel(service)
        await search(viewModel, ids: places)
        guard case .results(let results) = viewModel.state else {
            XCTFail("expected results, got \(viewModel.state)")
            return
        }
        XCTAssertEqual(results.failedChunks, 0)
        let callCount = await service.calls.count
        XCTAssertEqual(callCount, 2)
    }

    // MARK: - 458-place list

    func testFourHundredFiftyEightPlacesCompleteInSixChunks() async {
        let service = ScriptedAvailabilityService()
        await service.configure(defaultSuccessChecked: 1)
        let viewModel = viewModel(service)
        let places = ids(458)
        await search(viewModel, ids: places)

        guard case .results(let results) = viewModel.state else {
            XCTFail("expected results, got \(viewModel.state)")
            return
        }
        XCTAssertTrue(results.isComplete)
        XCTAssertEqual(results.failedChunks, 0)
        XCTAssertEqual(results.checkedOnProvider, 6, "one Resy hit recorded per successful chunk")
        let calls = await service.calls
        XCTAssertEqual(calls.count, 6)
        XCTAssertEqual(calls.map { $0.placeIds.count }.sorted(), [10, 10, 10, 128, 150, 150])
        XCTAssertEqual(Set(calls.flatMap(\.placeIds)), Set(places))
        XCTAssertEqual(viewModel.resultsSummary, "Checked 6 places on Resy · 0 have tables")
        XCTAssertFalse(viewModel.showsSearchShimmer)
    }

    // MARK: - Partial copy

    func testPartialResultsCopyDoesNotReadAsATotal() async {
        let service = ScriptedAvailabilityService()
        let places = ids(300)
        // Five chunks; only the first succeeds, the others fail without retrying.
        await service.configure(
            outcomes: Dictionary(uniqueKeysWithValues: [10, 20, 30, 180].map { (places[$0], [.failure(.failed)]) }),
            defaultSuccessChecked: 29
        )
        let viewModel = viewModel(service)
        await search(viewModel, ids: places)

        guard case .results(let results) = viewModel.state else {
            XCTFail("expected results, got \(viewModel.state)")
            return
        }
        XCTAssertTrue(results.isComplete)
        XCTAssertEqual(results.failedChunks, 4)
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
        while !(await hanging.hasStarted), Date() < deadline {
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
        let started = await hanging.hasStarted
        XCTAssertTrue(started)
        XCTAssertTrue(viewModel.showsSearchShimmer)
        XCTAssertNil(viewModel.resultsSummary, "no checking/checked sentence while the search is running")
        await hanging.release()
        let done = Date().addingTimeInterval(2)
        while viewModel.isLoading || viewModel.isStreaming, Date() < done {
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
        XCTAssertFalse(viewModel.showsSearchShimmer)
        XCTAssertNotNil(viewModel.resultsSummary)
    }
}

/// Holds the first search until `release()` is called so the in-flight UI can be asserted.
private actor HangingAvailabilityService: TableAvailabilityFetching {
    private var started = false
    private var released = false

    var hasStarted: Bool { started }

    func release() {
        released = true
    }

    func search(listId: String, request: TableAvailabilityRequest) async throws -> TableAvailabilityResponse {
        started = true
        while !released && !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        return TableAvailabilityResponse(checked: 0, places: [])
    }
}
