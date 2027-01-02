//
//  SearchViewModel.swift
//  loc
//
//  Created by Andrew Hartsfield II on 11/5/24.
//  Refactored for clean MVVM with single responsibility
//

import SwiftUI
import Combine
import CoreLocation
import MapKit

/// ViewModel for search functionality
/// Single Responsibility: Coordinate search operations and manage search state
@MainActor
class SearchViewModel: ObservableObject {
    // MARK: - Published State
    @Published var searchText = ""
    @Published var searchResults: [MesaPlaceSuggestion] = []
    @Published var userResults: [ProfileData] = []
    @Published var searchError: String?
    @Published var showNoPlaceFound: Bool = false
    @Published var isSearching: Bool = false

    /// Places | People toggle. Defaults to Places each time the search page opens.
    @Published private(set) var mode: SearchMode = .places

    /// True after a People search finished with no matches.
    @Published var showNoUserFound: Bool = false

    /// Keyword-matched results from local database
    @Published var keywordResults: [DetailPlace] = []
    @Published var matchedKeyword: String? = nil
    @Published var hasMoreKeywordResults: Bool = false
    @Published var isLoadingMoreKeywords: Bool = false

    /// AI-powered suggestions child ViewModel
    let aiSuggestionsViewModel = AISuggestionsViewModel()

    /// Snapshot of user profile photos - updates only when search completes
    /// This prevents main thread blocking from reactive observation of ProfilePhotoCache
    @Published private(set) var userPhotosSnapshot: [String: UIImage] = [:]

    /// Current map region for viewport-based keyword searches
    /// Set by parent view to enable location-aware keyword results
    var currentMapRegion: MKCoordinateRegion?

    // MARK: - Dependencies (Services only, NOT other ViewModels)
    private let placeService: PlaceService
    private let userService: UserService
    private let locationManager: LocationManager
    private let searchService = PlaceSearchService()
    private let photoCache = ProfilePhotoCache.shared
    private let recentSearchesService = RecentSearchesService.shared
    
    // MARK: - Computed Properties

    /// Recent selections (places & users) - delegated to service (no local state duplication)
    var recentSelections: [RecentSelection] {
        recentSearchesService.getRecentSelections()
    }

    /// Parses searchText as GPS coordinates in decimal or degree-cardinal formats
    var parsedCoordinate: CLLocationCoordinate2D? {
        let trimmed = searchText.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }

        return parseDecimalCoordinate(trimmed) ?? parseDegreeCardinalCoordinate(trimmed)
    }

    /// Parses plain decimal coordinates (e.g. "40.71, -74.00" / "40.71,-74.00" / "40.71 -74.00")
    private func parseDecimalCoordinate(_ text: String) -> CLLocationCoordinate2D? {
        let pattern = #"^(-?\d+\.?\d*)[,\s]+(-?\d+\.?\d*)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let latRange = Range(match.range(at: 1), in: text),
              let lonRange = Range(match.range(at: 2), in: text),
              let lat = Double(text[latRange]),
              let lon = Double(text[lonRange]) else {
            return nil
        }

        guard lat >= -90, lat <= 90, lon >= -180, lon <= 180 else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }

    /// Parses degree-cardinal coordinates (e.g. "43.71469° N, 110.67206° W")
    private func parseDegreeCardinalCoordinate(_ text: String) -> CLLocationCoordinate2D? {
        let pattern = #"^(\d+\.?\d*)\s*°?\s*([NSns])\s*[,\s]+\s*(\d+\.?\d*)\s*°?\s*([EWew])$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let latNumRange = Range(match.range(at: 1), in: text),
              let latDirRange = Range(match.range(at: 2), in: text),
              let lonNumRange = Range(match.range(at: 3), in: text),
              let lonDirRange = Range(match.range(at: 4), in: text),
              var lat = Double(text[latNumRange]),
              var lon = Double(text[lonNumRange]) else {
            return nil
        }

        let latDir = text[latDirRange].uppercased()
        let lonDir = text[lonDirRange].uppercased()

        if latDir == "S" { lat = -lat }
        if lonDir == "W" { lon = -lon }

        guard lat >= -90, lat <= 90, lon >= -180, lon <= 180 else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }
    
    // MARK: - Private State
    private var searchCache: [String: [MesaPlaceSuggestion]] = [:]
    private var currentSearchTask: Task<Void, Never>?
    private var currentAISearchTask: Task<Void, Never>?  // Separate task for AI search
    private var cancellables = Set<AnyCancellable>()
    private var lastDebouncedQuery: String?
    private var keywordPageTask: Task<Void, Never>?
    private var hasSetupPipeline = false  // ✅ Track if pipeline is setup

    // Keyword pagination state
    private var keywordSearchOffset: Int = 0
    private(set) var currentKeywordTypes: [String] = []
    private let keywordPageSize: Int = 10
    
    // MARK: - Callbacks (instead of direct ViewModel references)
    var onPlaceSelected: ((DetailPlace) -> Void)?
    var onCitySelected: ((CitySearchResult) -> Void)?
    /// Called when the user picks a city/region result: just move the map there.
    var onRegionSelected: ((MKCoordinateRegion) -> Void)?
    
    // MARK: - Initialization
    init(placeService: PlaceService, userService: UserService, locationManager: LocationManager) {
        self.placeService = placeService
        self.userService = userService
        self.locationManager = locationManager
        
        // ✅ Staff Engineer: Defer Combine setup until needed (prevents main thread blocking)
    }
    
    // MARK: - Setup
    
    /// Setup search pipeline lazily (only when actually needed)
    /// Staff Engineer: Defer expensive work to prevent blocking during view creation
    func setupIfNeeded() {
        guard !hasSetupPipeline else { return }
        hasSetupPipeline = true
        setupSearchPipeline()
    }
    
    private func setupSearchPipeline() {
        // Debounced search pipeline (150ms for fast results)
        $searchText
            .debounce(for: .milliseconds(150), scheduler: DispatchQueue.main)
            .sink { [weak self] text in
                guard let self, text != self.lastDebouncedQuery else { return }
                self.lastDebouncedQuery = text
                guard text.count >= SearchPlan.minimumQueryLength else { return }
                self.currentSearchTask?.cancel()
                self.isSearching = true

                self.currentSearchTask = Task {
                    await self.performSearch(query: text)
                }
            }
            .store(in: &cancellables)

        // Separate AI search pipeline (500ms debounce - more expensive call)
        $searchText
            .debounce(for: .milliseconds(500), scheduler: DispatchQueue.main)
            .removeDuplicates()
            .filter { [weak self] text in
                guard let self = self else { return false }
                return SearchPlan.make(mode: self.mode, query: text).searchesAI && self.shouldUseAISearch(text)
            }
            .sink { [weak self] text in
                self?.currentAISearchTask?.cancel()

                self?.currentAISearchTask = Task {
                    await self?.searchAISuggestions(query: text)
                }
            }
            .store(in: &cancellables)

        // Clear results immediately when the query is too short to search
        $searchText
            .filter { $0.count < SearchPlan.minimumQueryLength }
            .sink { [weak self] _ in
                self?.clearResults()
                self?.lastDebouncedQuery = nil
            }
            .store(in: &cancellables)
    }
    
    // MARK: - Search Methods

    /// Clear all search results
    private func clearResults() {
        cancelKeywordPagination()
        currentSearchTask?.cancel()
        currentSearchTask = nil
        currentAISearchTask?.cancel()
        currentAISearchTask = nil
        searchResults = []
        userResults = []
        keywordResults = []
        matchedKeyword = nil
        userPhotosSnapshot = [:]  // Clear photo snapshot
        searchError = nil
        showNoPlaceFound = false
        showNoUserFound = false
        isSearching = false

        // Reset keyword search pagination state
        currentKeywordTypes = []
        keywordSearchOffset = 0
        hasMoreKeywordResults = false

        // Clear AI suggestions
        aiSuggestionsViewModel.clear()
    }
    
    /// Runs the searches the current mode calls for (Places: Google Places + keywords; People: users).
    private func performSearch(query: String) async {
        guard !Task.isCancelled else { return }
        cancelKeywordPagination()
        let plan = SearchPlan.make(mode: mode, query: query)

        // Places mode: serve cached place results instantly, still refreshing keyword matches.
        if plan.searchesPlaces, let cachedResults = searchCache[query] {
            searchResults = cachedResults
            showNoPlaceFound = cachedResults.isEmpty
            await searchByKeyword(query: query)
            if !Task.isCancelled { isSearching = false }
            return
        }

        // Clear previous results
        searchResults = []
        keywordResults = []
        matchedKeyword = nil
        searchError = nil
        showNoPlaceFound = false
        showNoUserFound = false

        await withTaskGroup(of: Void.self) { group in
            if plan.searchesPlaces {
                group.addTask { await self.searchPlaces(query: query) }
            }
            if plan.searchesUsers {
                group.addTask { await self.searchUsers(query: query) }
            }
            if plan.searchesKeywords {
                group.addTask { await self.searchByKeyword(query: query) }
            }
        }
        guard !Task.isCancelled else { return }
        if plan.searchesUsers { showNoUserFound = userResults.isEmpty }
        isSearching = false
    }

    /// Switches between Places and People and re-runs the current query for just that type.
    func selectMode(_ newMode: SearchMode) {
        guard newMode != mode else { return }
        mode = newMode
        cancelKeywordPagination()
        currentSearchTask?.cancel()
        currentAISearchTask?.cancel()
        aiSuggestionsViewModel.clear()
        searchResults = []
        userResults = []
        keywordResults = []
        matchedKeyword = nil
        hasMoreKeywordResults = false
        searchError = nil
        showNoPlaceFound = false
        showNoUserFound = false

        let query = searchText
        let plan = SearchPlan.make(mode: newMode, query: query)
        guard plan.searchesPlaces || plan.searchesUsers else {
            isSearching = false
            return
        }
        isSearching = true
        currentSearchTask = Task { await self.performSearch(query: query) }
        if plan.searchesAI {
            currentAISearchTask = Task { await self.searchAISuggestions(query: query) }
        }
    }

    /// Resets the toggle to Places; called when the search page opens.
    func resetModeToPlaces() {
        guard mode != .places else { return }
        mode = .places
        userResults = []
        showNoUserFound = false
    }

    /// Search for AI-powered suggestions
    private func searchAISuggestions(query: String) async {
        let latitude = locationManager.currentLocation?.coordinate.latitude ?? 40.7128
        let longitude = locationManager.currentLocation?.coordinate.longitude ?? -74.0060

        print("🤖 [AI Search] Calling AI suggestions API with query: '\(query)', lat: \(latitude), lng: \(longitude)")
        aiSuggestionsViewModel.search(query: query, latitude: latitude, longitude: longitude)
    }

    /// Search for places matching keyword-to-type mappings within current viewport
    private func searchByKeyword(query: String) async {
        let matches = KeywordMappingService.shared.findMatchingKeywords(in: query)

        guard let firstMatch = matches.first else {
            // No keyword matches found
            return
        }

        // Reset pagination for new search
        keywordSearchOffset = 0
        currentKeywordTypes = firstMatch.types

        // Get viewport bounds for location-aware results
        let bounds = getViewportBounds()

        do {
            // Fetch one extra to check if more results exist
            let places = try await SupabasePlaceService.shared.searchPlacesByTypes(
                types: firstMatch.types,
                bounds: bounds,
                limit: keywordPageSize + 1,
                offset: 0
            )

            guard !Task.isCancelled else { return }
            matchedKeyword = firstMatch.keyword

            // Check if there are more results
            if places.count > keywordPageSize {
                keywordResults = Array(places.prefix(keywordPageSize))
                hasMoreKeywordResults = true
            } else {
                keywordResults = places
                hasMoreKeywordResults = false
            }

            keywordSearchOffset = keywordResults.count
        } catch {
            // Don't log cancellation errors - expected when user types quickly
            if !Task.isCancelled && (error as NSError).code != NSURLErrorCancelled {
                print("❌ [SearchViewModel] Error searching by keyword: \(error)")
            }
        }
    }

    /// Load more keyword search results (pagination)
    func loadMoreKeywordResults() {
        guard !isLoadingMoreKeywords, hasMoreKeywordResults, !currentKeywordTypes.isEmpty else { return }

        isLoadingMoreKeywords = true

        keywordPageTask = Task {
            let bounds = getViewportBounds()

            do {
                let places = try await SupabasePlaceService.shared.searchPlacesByTypes(
                    types: currentKeywordTypes,
                    bounds: bounds,
                    limit: keywordPageSize + 1,
                    offset: keywordSearchOffset
                )

                guard !Task.isCancelled else { return }
                // Check if there are more results
                if places.count > keywordPageSize {
                    keywordResults.append(contentsOf: Array(places.prefix(keywordPageSize)))
                    hasMoreKeywordResults = true
                } else {
                    keywordResults.append(contentsOf: places)
                    hasMoreKeywordResults = false
                }

                keywordSearchOffset = keywordResults.count
            } catch {
                // Don't log cancellation errors
                if !Task.isCancelled && (error as NSError).code != NSURLErrorCancelled {
                    print("❌ [SearchViewModel] Error loading more keyword results: \(error)")
                }
            }

            guard !Task.isCancelled else { return }
            isLoadingMoreKeywords = false
            keywordPageTask = nil
        }
    }

    /// Cancels pagination so an earlier category cannot append results to a cleared or new search.
    private func cancelKeywordPagination() {
        keywordPageTask?.cancel()
        keywordPageTask = nil
        isLoadingMoreKeywords = false
    }
    
    /// Searches places and applies the response only if this search is still active.
    private func searchPlaces(query: String) async {
        let latitude = locationManager.currentLocation?.coordinate.latitude
        let longitude = locationManager.currentLocation?.coordinate.longitude

        let response: (results: [MesaPlaceSuggestion]?, error: String?) = await withCheckedContinuation { continuation in
            searchService.searchPlaces(
                query: query,
                latitude: latitude,
                longitude: longitude,
                onResultsUpdated: { results in
                    continuation.resume(returning: (results: results, error: nil))
                },
                onError: { error in
                    continuation.resume(returning: (results: nil, error: error))
                }
            )
        }
        guard !Task.isCancelled else { return }
        if let results = response.results {
            guard mode == .places else { return }
            searchResults = results
            showNoPlaceFound = results.isEmpty
            isSearching = false

            // Cache the results
            searchCache[query] = results
            limitCacheSize()
        } else {
            searchError = response.error
            showNoPlaceFound = false
            isSearching = false
        }
    }

    /// Searches users and publishes them, dropping the result if the mode or query changed meanwhile.
    private func searchUsers(query: String) async {
        let profiles: [ProfileData]? = await withCheckedContinuation { continuation in
            userService.searchUsers(query: query) { users, error in
                if let error = error {
                    print("⚠️ [SearchViewModel] User search error: \(error.localizedDescription)")
                }
                let profiles = users?.map { user in
                    ProfileData(
                        id: user.id,
                        firstName: user.firstName,
                        lastName: user.lastName,
                        email: user.email,
                        profilePhotoURL: user.profilePhotoURL,
                        phoneNumber: "",
                        fullNameLower: user.fullName.lowercased(),
                        fullName: user.fullName,
                        fcmToken: nil,
                        firebaseUid: nil,
                        supabaseUid: nil
                    )
                }
                continuation.resume(returning: profiles)
            }
        }
        guard !Task.isCancelled, mode == .people, let profiles else { return }
        userResults = profiles
        Task { @MainActor in
            // Prefetch photos using shared cache, then snapshot them to avoid reactive updates
            await self.prefetchProfilePhotos(for: profiles)
            self.createPhotoSnapshot()
        }
    }

    /// Prefetch profile photos for search results
    private func prefetchProfilePhotos(for users: [ProfileData]) async {
        await withTaskGroup(of: Void.self) { group in
            for user in users {
                guard let photoURL = user.profilePhotoURL else { continue }
                group.addTask {
                    await self.photoCache.loadPhoto(userId: user.id, photoURL: photoURL)
                }
            }
        }
    }
    
    /// Create a snapshot of current profile photos
    /// Single Responsibility: Provide view-ready photo data without reactive observation
    private func createPhotoSnapshot() {
        // Create a copy to avoid reactive binding to the cache's @Published property
        userPhotosSnapshot = photoCache.photos
    }
    
    // MARK: - Public Methods
    
    /// Handles selection of a place suggestion. Navigates immediately using data already in
    /// hand, then checks in the background whether the name actually matches a city in the
    /// user's social graph — redirecting to the city sheet only in that rare case. This avoids
    /// blocking every single suggestion tap on a network round-trip for a check that almost
    /// never applies.
    func selectSuggestion(_ suggestion: MesaPlaceSuggestion) {
        if suggestion.isGeographicArea {
            selectGeographicArea(suggestion)
            return
        }
        recentSearchesService.savePlace(
            id: suggestion.id,
            name: suggestion.name,
            address: suggestion.address
        )

        let minimalPlace = DetailPlace(
            googlePlaceId: suggestion.id,
            name: suggestion.name,
            address: suggestion.address,
            coordinate: suggestion.coordinate,
            source: suggestion.source
        )
        onPlaceSelected?(minimalPlace)

        Task {
            if let cityMatch = await matchCity(name: suggestion.name) {
                onCitySelected?(cityMatch)
            }
        }
    }

    /// Cities/regions: look up the area's bounds with MapKit and move the map there.
    /// No pin, no place sheet, nothing saved.
    private func selectGeographicArea(_ suggestion: MesaPlaceSuggestion) {
        let query = [suggestion.name, suggestion.address]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
        let hasCoordinate = abs(suggestion.coordinate.latitude) > 0.0001 || abs(suggestion.coordinate.longitude) > 0.0001
        Task { @MainActor in
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = query
            request.resultTypes = .address
            var region: MKCoordinateRegion?
            if let response = try? await MKLocalSearch(request: request).start() {
                region = response.boundingRegion
                if let item = response.mapItems.first,
                   let circle = item.placemark.region as? CLCircularRegion {
                    let meters = max(circle.radius * 2.2, 2000)
                    region = MKCoordinateRegion(center: circle.center, latitudinalMeters: meters, longitudinalMeters: meters)
                }
            }
            if region == nil, hasCoordinate {
                region = MKCoordinateRegion(
                    center: suggestion.coordinate,
                    span: MKCoordinateSpan(latitudeDelta: 0.2, longitudeDelta: 0.2)
                )
            }
            if let region {
                onRegionSelected?(region)
            } else {
                print("⚠️ [SearchViewModel] Couldn't locate area '\(query)'")
            }
        }
    }

    /// Checks if a name matches a city in the user's social graph.
    private func matchCity(name: String) async -> CitySearchResult? {
        guard let userId = SupabaseAuthService.shared.currentUserId else { return nil }
        let results = (try? await placeService.searchCities(userId: userId, query: name)) ?? []
        return results.first(where: { $0.cityName.lowercased() == name.lowercased() })
    }
    
    /// Save a user selection to recent history
    func saveUserSelection(_ user: ProfileData) {
        recentSearchesService.saveUser(
            id: user.id,
            name: user.fullName,
            profilePhotoURL: user.profilePhotoURL?.absoluteString
        )
    }

    /// Save an AI-suggested place selection to recent history
    func saveAIPlaceSelection(_ place: DetailPlace) {
        recentSearchesService.savePlace(
            id: place.id.uuidString,
            name: place.name,
            address: place.address
        )
    }
    
    /// Handle selection of a recent place (fetch full details and navigate)
    /// Uses PlaceSearchService to resolve external IDs (Google/Mapbox) via Mesa backend
    func selectRecentPlace(id: String) {
        searchService.retrievePlaceById(placeId: id) { [weak self] result in
            DispatchQueue.main.async {
                switch result {
                case .success(let place):
                    guard let fullPlace = place as? DetailPlace else {
                        print("⚠️ [SearchViewModel] Failed to cast place result to DetailPlace")
                        return
                    }
                    self?.onPlaceSelected?(fullPlace)
                case .failure(let error):
                    print("⚠️ [SearchViewModel] Failed to fetch recent place: \(error.localizedDescription)")
                }
            }
        }
    }
    
    /// Clear recent selection history
    func clearRecentSearches() {
        recentSearchesService.clearAll()
        objectWillChange.send()  // Notify views to refresh
    }
    
    // MARK: - AI Search Detection

    /// Determine if a query should trigger AI search
    /// Simple rule: if query is long enough, use AI search
    private func shouldUseAISearch(_ query: String) -> Bool {
        let shouldTrigger = query.count > 15

        if shouldTrigger {
            print("🤖 [AI Search] Triggering for query (\(query.count) chars): '\(query)'")
        }

        return shouldTrigger
    }

    // MARK: - Cache Management

    /// Limit cache size to prevent memory issues
    private func limitCacheSize() {
        if searchCache.count > 50 {
            let keysToRemove = Array(searchCache.keys.prefix(searchCache.count - 50))
            keysToRemove.forEach { searchCache.removeValue(forKey: $0) }
        }
    }

    // MARK: - Viewport Helpers

    /// Convert current map region to adaptive viewport bounds for database queries
    /// Uses ViewportBoundsHelper to ensure bounds are within reasonable min/max thresholds
    /// Falls back to user's current location if no map region is available
    private func getViewportBounds() -> (northLat: Double, southLat: Double, eastLng: Double, westLng: Double)? {
        return ViewportBoundsHelper.getAdaptiveBounds(
            from: currentMapRegion,
            fallbackLocation: locationManager.currentLocation?.coordinate
        )
    }
}
