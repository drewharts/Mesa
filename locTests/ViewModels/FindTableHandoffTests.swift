//
//  FindTableHandoffTests.swift
//  locTests
//
//  The Explore "Find a table" form must appear immediately (not after a long settle delay or a
//  places/reservable network fetch). SwiftUI retries stay in place if the first present is dropped.
//

import XCTest
@testable import loc

private struct IdleAvailabilityService: TableAvailabilityFetching {
    func search(listId: String, request: TableAvailabilityRequest) async throws -> TableAvailabilityResponse {
        TableAvailabilityResponse(checked: 0, places: [])
    }
}

@MainActor
final class FindTableHandoffTests: XCTestCase {

    /// The handoff presents the form before waiting to see whether SwiftUI kept it.
    func testPresentFormWhenHostSettledPresentsImmediately() async {
        let viewModel = FindTableViewModel(service: IdleAvailabilityService())
        XCTAssertFalse(viewModel.isFormPresented)

        let started = Date()
        let task = Task { await viewModel.presentFormWhenHostSettled(listId: "list-1") }
        // The old handoff slept 700ms before presenting. Fail if it is not up within 100ms.
        let deadline = Date().addingTimeInterval(0.1)
        while !viewModel.isFormPresented && Date() < deadline {
            await Task.yield()
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
        XCTAssertTrue(viewModel.isFormPresented, "form should be presented immediately, not after a settle delay")
        XCTAssertLessThan(Date().timeIntervalSince(started), 0.2)
        XCTAssertEqual(viewModel.partySize, 2)
        XCTAssertEqual(viewModel.preset, .tonight)

        task.cancel()
        _ = await task.value
    }
}
