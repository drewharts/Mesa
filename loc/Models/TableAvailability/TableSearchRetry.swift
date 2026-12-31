//
//  TableSearchRetry.swift
//  loc
//
//  Pure retry and pacing policy for Find a table: honor 429 Retry-After, back off on transient
//  errors, and stay within the backend's 30 requests and 1200 place ids per user per minute limit.
//

import Foundation

enum TableSearchRetry {
    /// Matches `RATE_LIMIT_REQUESTS` on POST /lists/<id>/availability.
    static let requestsPerMinute = 30
    /// Matches `RATE_LIMIT_PLACE_IDS`; retries count again, as they do on the backend.
    static let placeIdsPerMinute = 1200
    /// Matches `RATE_LIMIT_WINDOW_S` on that endpoint.
    static let window: TimeInterval = 60
    /// Attempts per chunk, including the first try.
    static let maxAttempts = 5
    /// Upper bound on a single backoff sleep (seconds).
    static let maxBackoff: TimeInterval = 60

    /// True when the chunk should be tried again (another attempt remains).
    static func isRetryable(_ error: TableAvailabilityError) -> Bool {
        switch error {
        case .rateLimited, .transient: return true
        case .unavailable, .failed: return false
        }
    }

    /// Seconds to wait after a failed attempt before the next try. `attempt` is the try that just failed (1-based).
    /// A 429's Retry-After, when present, is used as-is (capped). Otherwise this returns 0 and pacing applies.
    static func retryDelay(error: TableAvailabilityError, attempt: Int) -> TimeInterval {
        switch error {
        case .rateLimited(let retryAfter):
            guard let retryAfter else { return 0 }
            return min(max(retryAfter, 0), maxBackoff)
        case .transient:
            let step = min(maxBackoff, pow(2, Double(attempt - 1)))
            return step
        case .unavailable, .failed:
            return 0
        }
    }

    /// A request start and how many place ids it sent.
    struct RequestStart {
        let date: Date
        let count: Int
    }

    /// Seconds to wait until both the request limit and the place-id budget allow a request of `count` places.
    static func placeBudgetDelay(now: Date, recentStarts: [RequestStart], count: Int) -> TimeInterval {
        let requestDelay = pacingDelay(now: now, recentStarts: recentStarts.map(\.date))
        let cutoff = now.addingTimeInterval(-window)
        let inWindow = recentStarts.filter { $0.date > cutoff }.sorted { $0.date < $1.date }
        var used = inWindow.reduce(0) { $0 + $1.count }
        var placeDelay: TimeInterval = 0
        for start in inWindow where used + count > placeIdsPerMinute {
            used -= start.count
            placeDelay = max(0, window - now.timeIntervalSince(start.date))
        }
        return max(requestDelay, placeDelay)
    }

    /// Seconds to wait before starting a request so at most `requestsPerMinute` starts fall in the last `window`.
    /// `recentStarts` may include older timestamps; those outside the window are ignored.
    static func pacingDelay(now: Date, recentStarts: [Date],
                            limit: Int = requestsPerMinute, window: TimeInterval = window) -> TimeInterval {
        let cutoff = now.addingTimeInterval(-window)
        let inWindow = recentStarts.filter { $0 > cutoff }.sorted()
        guard inWindow.count >= limit, let oldest = inWindow.first else { return 0 }
        return max(0, window - now.timeIntervalSince(oldest))
    }
}

/// Serializes request starts so concurrent chunks honor the request and place-id caps together.
actor TableSearchPacer {
    private var recentStarts: [TableSearchRetry.RequestStart] = []
    private let sleep: @Sendable (TimeInterval) async -> Void

    init(sleep: @escaping @Sendable (TimeInterval) async -> Void) {
        self.sleep = sleep
    }

    /// Waits until a request slot is free, then records this start.
    func waitTurn(count: Int) async {
        while !Task.isCancelled {
            let now = Date()
            let delay = TableSearchRetry.placeBudgetDelay(now: now, recentStarts: recentStarts, count: count)
            if delay <= 0 {
                recentStarts.removeAll { $0.date <= now.addingTimeInterval(-TableSearchRetry.window) }
                recentStarts.append(TableSearchRetry.RequestStart(date: now, count: count))
                return
            }
            await sleep(delay)
        }
    }
}
