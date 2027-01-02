//
//  TableSearchRetryTests.swift
//  locTests
//
//  Retry/pacing for Find a table: 429 honors Retry-After, transient errors back off,
//  and starts stay within the backend's 30 requests per minute.
//

import XCTest
@testable import loc

final class TableSearchRetryTests: XCTestCase {

    // MARK: - Retryable errors

    func testRetryableErrors() {
        XCTAssertTrue(TableSearchRetry.isRetryable(.rateLimited(retryAfter: 12)))
        XCTAssertTrue(TableSearchRetry.isRetryable(.rateLimited(retryAfter: nil)))
        XCTAssertTrue(TableSearchRetry.isRetryable(.transient))
        XCTAssertFalse(TableSearchRetry.isRetryable(.failed))
        XCTAssertFalse(TableSearchRetry.isRetryable(.unavailable))
    }

    // MARK: - Retry-After and backoff

    func testRetryDelayHonorsRetryAfterAndCapsIt() {
        XCTAssertEqual(TableSearchRetry.retryDelay(error: .rateLimited(retryAfter: 12), attempt: 1), 12)
        XCTAssertEqual(TableSearchRetry.retryDelay(error: .rateLimited(retryAfter: 0), attempt: 1), 0)
        XCTAssertEqual(TableSearchRetry.retryDelay(error: .rateLimited(retryAfter: -3), attempt: 1), 0)
        XCTAssertEqual(TableSearchRetry.retryDelay(error: .rateLimited(retryAfter: 10_000), attempt: 1),
                       TableSearchRetry.maxBackoff)
        XCTAssertEqual(TableSearchRetry.retryDelay(error: .rateLimited(retryAfter: nil), attempt: 1), 0)
    }

    func testTransientBackoffDoublesThenCaps() {
        XCTAssertEqual(TableSearchRetry.retryDelay(error: .transient, attempt: 1), 1)
        XCTAssertEqual(TableSearchRetry.retryDelay(error: .transient, attempt: 2), 2)
        XCTAssertEqual(TableSearchRetry.retryDelay(error: .transient, attempt: 3), 4)
        XCTAssertEqual(TableSearchRetry.retryDelay(error: .transient, attempt: 10), TableSearchRetry.maxBackoff)
        XCTAssertEqual(TableSearchRetry.retryDelay(error: .failed, attempt: 1), 0)
    }

    // MARK: - Pacing (30/min)

    func testPacingAllowsUpToThirtyStartsInAWindow() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let five = (0..<29).map { now.addingTimeInterval(Double($0) / 10) }
        XCTAssertEqual(TableSearchRetry.pacingDelay(now: now.addingTimeInterval(5), recentStarts: five), 0)
        let six = five + [now.addingTimeInterval(5)]
        XCTAssertEqual(TableSearchRetry.pacingDelay(now: now.addingTimeInterval(5), recentStarts: six), 55,
                       accuracy: 0.01)
    }

    func testPacingWaitsForPlaceIdBudget() {
        let now = Date(timeIntervalSince1970: 3_000_000)
        let starts = (0..<8).map { TableSearchRetry.RequestStart(date: now.addingTimeInterval(Double($0)), count: 150) }
        XCTAssertEqual(TableSearchRetry.placeIdsPerMinute, 1200)
        XCTAssertEqual(TableSearchRetry.placeBudgetDelay(now: now.addingTimeInterval(10),
                                                         recentStarts: Array(starts.prefix(7)), count: 150), 0)
        XCTAssertEqual(TableSearchRetry.placeBudgetDelay(now: now.addingTimeInterval(10),
                                                         recentStarts: starts, count: 10), 50, accuracy: 0.01)
        XCTAssertEqual(TableSearchRetry.placeBudgetDelay(now: now.addingTimeInterval(60),
                                                         recentStarts: starts, count: 150), 0)
    }

    func testPacingIgnoresStartsOutsideTheWindow() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let starts = (0..<6).map { now.addingTimeInterval(Double($0) - 60) }
        XCTAssertEqual(TableSearchRetry.pacingDelay(now: now, recentStarts: starts), 0)
    }

    func testNewYorkListWithLargeChunksNeedsNoPacingWait() {
        // 458 places: 6 requests, under 30/min, so the whole search can start immediately.
        let now = Date(timeIntervalSince1970: 2_000_000)
        let fourStarts = (0..<4).map { now.addingTimeInterval(Double($0)) }
        XCTAssertEqual(TableSearchRetry.pacingDelay(now: now.addingTimeInterval(3), recentStarts: fourStarts), 0)
        XCTAssertLessThanOrEqual(TableSearchPlanner.chunks((0..<458).map { "p\($0)" }).count,
                                 TableSearchRetry.requestsPerMinute)
    }
}
