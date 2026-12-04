//
//  PlaceTimesService.swift
//  loc
//
//  Calls POST /places/<place_id>/availability on the Mesa backend: the Resy and OpenTable times for one place.
//  The response has the same shape as the list endpoint's, with one entry per provider the place has.
//  A 404/405/501 means the backend does not offer it yet (TableAvailabilityError.unavailable).
//

import Foundation

/// Abstraction over the per-place availability call so the store and view model can be tested without the network.
protocol PlaceTimesFetching: Sendable {
    /// Fetches the times for a place on the selected day and party size.
    func times(placeId: String, selection: PlaceTimesSelection) async throws -> TableAvailabilityResponse
}

struct PlaceTimesService: PlaceTimesFetching {
    static let shared = PlaceTimesService()

    private static let requestTimeout: TimeInterval = 30
    private let baseURL: String

    /// Creates the service against a backend base URL (defaults to the configured one).
    init(baseURL: String = MesaBackendConfig.baseURL) {
        self.baseURL = baseURL
    }

    /// Builds the POST request for a place's availability; the token is optional.
    static func makeRequest(baseURL: String, placeId: String, selection: PlaceTimesSelection,
                            accessToken: String?, calendar: Calendar = .current) throws -> URLRequest {
        guard let encoded = placeId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "\(baseURL)/places/\(encoded)/availability") else {
            throw TableAvailabilityError.failed
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = requestTimeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let accessToken {
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONEncoder().encode(selection.request(calendar: calendar))
        return request
    }

    /// Fetches the times for a place on the selected day and party size.
    func times(placeId: String, selection: PlaceTimesSelection) async throws -> TableAvailabilityResponse {
        let token = try? await SupabaseAuthService.shared.getSession().accessToken
        let request = try Self.makeRequest(baseURL: baseURL, placeId: placeId, selection: selection, accessToken: token)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw TableAvailabilityError.failed }
        if let failure = TableAvailabilityService.error(forStatusCode: http.statusCode) { throw failure }
        do {
            return try JSONDecoder().decode(TableAvailabilityResponse.self, from: data)
        } catch {
            throw TableAvailabilityError.failed
        }
    }
}
