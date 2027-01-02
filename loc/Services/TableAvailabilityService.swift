//
//  TableAvailabilityService.swift
//  loc
//
//  Calls POST /lists/<list_id>/availability on the Mesa backend with the user's auth token.
//  A 404/405/501 means the endpoint is not deployed or is switched off; that is remembered for the
//  session so the "Find a table" entry point can hide itself.
//

import Foundation

/// Why an availability search failed.
enum TableAvailabilityError: Error, Equatable {
    /// The backend does not offer the feature (404/405/501).
    case unavailable
    /// A non-retryable failure (4xx other than 404/405/429/408, or a malformed response).
    case failed
    /// 429; `retryAfter` is the server's Retry-After in seconds when it sent one.
    case rateLimited(retryAfter: TimeInterval?)
    /// A retryable failure (network, 408, 5xx).
    case transient
}

/// Abstraction over the availability call so view models can be tested without the network.
protocol TableAvailabilityFetching {
    /// Searches the list's places for open tables.
    func search(listId: String, request: TableAvailabilityRequest) async throws -> TableAvailabilityResponse
}

struct TableAvailabilityService: TableAvailabilityFetching {
    static let shared = TableAvailabilityService()

    /// Deterministic availability for the Find a table UI test. Always the real service in Release builds.
    static var findTableDefault: TableAvailabilityFetching {
        #if DEBUG
        if ProcessInfo.processInfo.environment["UITEST_TABLE_AVAILABILITY"] == "1" {
            return UITestTableAvailabilityService()
        }
        #endif
        return shared
    }

    /// Availability checks fan out to the reservation provider, so allow more time than a normal call.
    private static let requestTimeout: TimeInterval = 45
    /// Status codes meaning "this backend does not offer the feature".
    private static let unavailableStatusCodes: Set<Int> = [404, 405, 501]

    private let baseURL: String

    /// Creates the service against a backend base URL (defaults to the configured one).
    init(baseURL: String = MesaBackendConfig.baseURL) {
        self.baseURL = baseURL
    }

    /// Builds the POST request for a list's availability search; the token is optional.
    static func makeRequest(baseURL: String, listId: String, body: TableAvailabilityRequest, accessToken: String?) throws -> URLRequest {
        guard let encoded = listId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "\(baseURL)/lists/\(encoded)/availability") else {
            throw TableAvailabilityError.failed
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = requestTimeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let accessToken {
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONEncoder().encode(body)
        return request
    }

    /// Maps an HTTP status code to an error, or nil for success (no Retry-After).
    static func error(forStatusCode code: Int) -> TableAvailabilityError? {
        error(forCode: code, retryAfter: nil)
    }

    /// Maps an HTTP response to an error, reading Retry-After on 429.
    static func error(for response: HTTPURLResponse, now: Date = Date()) -> TableAvailabilityError? {
        error(forCode: response.statusCode, retryAfter: retryAfterSeconds(response, now: now))
    }

    /// Formats `date` as an RFC 1123 HTTP-date (for tests and Retry-After parsing).
    static func httpDateString(_ date: Date) -> String {
        httpDateFormatter.string(from: date)
    }

    /// A missing or inaccessible list is a failure of this search, not evidence that the whole feature is unavailable.
    static func listError(for response: HTTPURLResponse, data: Data) -> TableAvailabilityError? {
        if response.statusCode == 404,
           let body = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
           body["error"] as? String == "List not found" {
            return .failed
        }
        return error(for: response)
    }

    private static func error(forCode code: Int, retryAfter: TimeInterval?) -> TableAvailabilityError? {
        if (200...299).contains(code) { return nil }
        if unavailableStatusCodes.contains(code) { return .unavailable }
        if code == 429 { return .rateLimited(retryAfter: retryAfter) }
        if [408, 500, 502, 503, 504].contains(code) { return .transient }
        return .failed
    }

    private static let httpDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
        return formatter
    }()

    private static func retryAfterSeconds(_ response: HTTPURLResponse, now: Date) -> TimeInterval? {
        guard let raw = response.value(forHTTPHeaderField: "Retry-After")?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else { return nil }
        if let seconds = TimeInterval(raw) { return max(0, seconds) }
        if let date = httpDateFormatter.date(from: raw) { return max(0, date.timeIntervalSince(now)) }
        return nil
    }

    /// Searches the list's places for open tables; records an "unavailable" backend for the session.
    func search(listId: String, request body: TableAvailabilityRequest) async throws -> TableAvailabilityResponse {
        let token = try? await SupabaseAuthService.shared.getSession().accessToken
        let request = try Self.makeRequest(baseURL: baseURL, listId: listId, body: body, accessToken: token)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw TableAvailabilityError.transient
        }
        guard let http = response as? HTTPURLResponse else { throw TableAvailabilityError.transient }
        if let failure = Self.listError(for: http, data: data) {
            if failure == .unavailable { TableAvailabilityGate.markUnavailable() }
            throw failure
        }
        do {
            return try JSONDecoder().decode(TableAvailabilityResponse.self, from: data)
        } catch {
            throw TableAvailabilityError.failed
        }
    }
}

/// Session-wide memory of whether the backend offers availability search.
enum TableAvailabilityGate {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var unavailable = false

    /// True until the backend has answered "not available" once this session.
    static var isOffered: Bool {
        lock.lock()
        defer { lock.unlock() }
        return !unavailable
    }

    /// Remembers that the backend does not offer the feature (until the app restarts).
    static func markUnavailable() {
        lock.lock()
        defer { lock.unlock() }
        unavailable = true
    }
}

#if DEBUG
/// First batch arrives quickly; later batches wait so the UI test can capture the partial results.
private actor UITestTableAvailabilityService: TableAvailabilityFetching {
    private var calls = 0

    func search(listId: String, request: TableAvailabilityRequest) async throws -> TableAvailabilityResponse {
        calls += 1
        let index = calls
        try await Task.sleep(nanoseconds: index == 1 ? 3_000_000_000 : 22_000_000_000)
        let ids = request.placeIds ?? []
        let places = ids.enumerated().map { offset, id in
            let available = offset == 0 || offset % 3 == 1
            return PlaceTableAvailability(
                placeId: id, provider: "resy",
                slots: available ? [TableSlot(time: "19:00"), TableSlot(time: "20:00")] : [],
                status: available ? .available : .noTables
            )
        }
        return TableAvailabilityResponse(checked: ids.count, places: places)
    }
}
#endif
