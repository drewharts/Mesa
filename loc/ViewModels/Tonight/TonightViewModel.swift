//
//  TonightViewModel.swift
//  loc
//
//  Drives the Tonight sheet: shows 3 picks instantly with no input
//  (current location, vibe inferred from the time of day, all friends'
//  saves), lets the user optionally switch the vibe, and starts a group pick
//  with one tap.
//

import Foundation
import CoreLocation

@MainActor
final class TonightViewModel: ObservableObject {
    enum State: Equatable {
        case loading
        case loaded([TonightPick])
        case empty(String)
    }

    @Published private(set) var state: State = .loading
    @Published private(set) var vibe: TonightVibe = .inferred()
    @Published private(set) var hasLocation = false
    @Published private(set) var isSharing = false
    /// Active and recently decided group picks (empty if the server doesn't have my_group_picks yet).
    @Published private(set) var myPicks: [GroupPickSummary] = []
    /// True when more than one page of picks is available ("More options").
    @Published private(set) var canShowMore = false
    /// True when nothing fitting is open and the picks are the places opening soonest.
    @Published private(set) var openingLaterMode = false

    private let userSession: UserSession
    private let locationManager: LocationManager
    private let tonightService: TonightService
    private let groupPickService: GroupPickService
    private let shareService = PlaceShareService()

    private var candidates: [TonightCandidate] = []
    private var details: [String: DetailPlace] = [:]
    private var friendNames: [String: String] = [:]
    private var origin: CLLocation?
    private var hasLoaded = false
    /// Page 0 is the top picks; later pages are the next best candidates, `TonightRanker.resultCount` at a time.
    private var pages: [[TonightPick]] = []
    private var pageIndex = 0
    #if DEBUG
    /// Screenshot mode: place ids (details keys) whose thumbnail could not be loaded; they are never ranked.
    var screenshotRejectedPlaceIds: Set<String> = []
    #endif

    init(
        userSession: UserSession,
        locationManager: LocationManager,
        tonightService: TonightService = .shared,
        groupPickService: GroupPickService = .shared
    ) {
        self.userSession = userSession
        self.locationManager = locationManager
        self.tonightService = tonightService
        self.groupPickService = groupPickService
    }

    var pagesFlattened: [TonightPick] { pages.flatMap { $0 } }
    var candidatesBySaves: [TonightCandidate] { candidates.sorted { $0.saverIds.count > $1.saverIds.count } }
    var groupPickServiceForPlan: GroupPickService { groupPickService }
    func detailsFor(_ placeId: String) -> DetailPlace? { details[placeId.lowercased()] ?? details[placeId] }

    var picks: [TonightPick] {
        if case .loaded(let picks) = state { return picks }
        return []
    }

    // MARK: - Loading

    /// Loads candidates once per sheet presentation and shows the top picks for the inferred vibe.
    func loadIfNeeded() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        Analytics.track(.tonightOpened, ["vibe": vibe.rawValue])
        async let picksLoad: Void = loadMyPicks()
        await load()
        await picksLoad
    }

    /// Loads the user's active/decided group picks for the "Your picks" row. Failure just hides the row.
    func loadMyPicks() async {
        let picks = await groupPickService.fetchMyPicks()
        // Hide finished picks older than ~12h and stuck ones whose deadline passed long ago.
        let cutoff = Date().addingTimeInterval(-12 * 3600)
        let fresh = picks.filter { p in
            if p.isDecided { return (p.decidedAt ?? .distantPast) > cutoff }
            if let decideAt = p.decideAt { return decideAt > cutoff }
            return true
        }
        myPicks = Array(fresh.prefix(3))
        if !picks.isEmpty {
            Analytics.track(.tonightPicksRowShown, [
                "count": picks.count,
                "needs_vote": picks.filter(\.needsMyVote).count,
                "decided": picks.filter(\.isDecided).count
            ])
        }
    }

    /// Opens a group pick from the row.
    func openPick(_ summary: GroupPickSummary) {
        Analytics.track(.tonightPicksRowTapped, ["decided": summary.isDecided, "needs_vote": summary.needsMyVote])
        PresentationService.shared.present(.groupPick(pickId: summary.id))
    }

    /// Swaps in the next best places from the same ranked list, wrapping back to the top picks.
    func showMoreOptions() {
        guard pages.count > 1 else { return }
        pageIndex = (pageIndex + 1) % pages.count
        state = .loaded(pages[pageIndex])
        Analytics.track(.tonightMoreOptions, ["page": pageIndex, "vibe": vibe.rawValue])
    }

    /// Fetches saves from the user's circle (no Google calls) and ranks them.
    func load() async {
        guard let userId = userSession.currentUserId else {
            state = .empty("Sign in to see tonight's picks.")
            return
        }
        // Reopening within 10 minutes shows the last picks instantly, then refreshes quietly.
        let cached = Self.cache.flatMap { $0.userId == userId && Date().timeIntervalSince($0.at) < 600 ? $0 : nil }
        if let cached {
            candidates = cached.candidates
            details = cached.details
            friendNames = cached.friendNames
            origin = cached.origin
            hasLocation = origin != nil
            rerank(reportAnalytics: false)
        } else {
            state = .loading
        }
        let started = Date()

        // Location and friends no longer wait on each other.
        async let locationFix = currentLocation()
        async let friendsLoad = tonightService.fetchFriends(userId: userId)
        let friends = await friendsLoad
        friendNames = Dictionary(friends.map { ($0.id.lowercased(), $0.firstName) }, uniquingKeysWith: { a, _ in a })
        async let candidatesLoad = tonightService.fetchCandidates(userId: userId, friendIds: friends.map(\.id))
        origin = await locationFix
        hasLocation = origin != nil
        // Learn the real time zone where the user is (the phone clock may be on home time while
        // travelling), so nearby places are judged open/closed in their own local time.
        // Runs alongside the candidate fetch instead of before it.
        let geocodeOrigin = origin
        async let timeZoneLoad: TimeZone? = {
            guard let geocodeOrigin else { return nil }
            return try? await CLGeocoder().reverseGeocodeLocation(geocodeOrigin).first?.timeZone
        }()
        candidates = await candidatesLoad
        if let origin, let tz = await timeZoneLoad {
            PlaceTimeZoneCache.shared.addAnchor(latitude: origin.coordinate.latitude,
                                                longitude: origin.coordinate.longitude, timeZone: tz)
        }

        let ids = await tonightService.detailIds(for: candidates, near: origin)
        // Show picks from the nearest 30 places first, then fill in the rest.
        let firstIds = Array(ids.prefix(30))
        let restIds = Array(ids.dropFirst(30))
        async let restLoad = tonightService.fetchDetailsParallel(ids: restIds)
        let first = await tonightService.fetchDetailsParallel(ids: firstIds)
        if cached == nil, !first.isEmpty {
            details = first
            rerank(reportAnalytics: false)
            if case .loaded = state {} else if !restIds.isEmpty { state = .loading }
        }
        details = first.merging(await restLoad) { a, _ in a }
        rerank(reportAnalytics: true)
        #if DEBUG
        await verifyScreenshotThumbnails()
        #endif
        Self.cache = (userId, candidates, details, friendNames, origin, Date())
        Analytics.track(.tonightLoaded, [
            "ms": Int(Date().timeIntervalSince(started) * 1000),
            "candidates": candidates.count,
            "details": details.count,
            "from_cache": cached != nil
        ])
    }

    /// Details the ranker may use (screenshot mode drops places whose thumbnail failed to load).
    private var rankableDetails: [String: DetailPlace] {
        #if DEBUG
        if ScreenshotPrivacy.isActive { return details.filter { !screenshotRejectedPlaceIds.contains($0.key) } }
        #endif
        return details
    }

    /// Last Tonight load, so reopening the sheet is instant.
    private static var cache: (userId: String, candidates: [TonightCandidate], details: [String: DetailPlace],
                               friendNames: [String: String], origin: CLLocation?, at: Date)?

    /// Switches the vibe and re-ranks locally (no network).
    func selectVibe(_ newVibe: TonightVibe) {
        guard newVibe != vibe else { return }
        vibe = newVibe
        guard !candidates.isEmpty else { return }
        rerank(reportAnalytics: true)
    }

    /// Re-ranks the cached candidates for the current vibe and publishes the result.
    private func rerank(reportAnalytics: Bool) {
        guard let userId = userSession.currentUserId else { return }
        let ranker = TonightRanker(vibe: vibe, origin: origin, currentUserId: userId, friendNames: friendNames)
        let details = rankableDetails
        let picks = ranker.rank(candidates: candidates, places: details, widenUntil: TonightRanker.minNearby)
        // Page 0 is the top picks; extra pages come from a wider ranking, minus what's already shown.
        let shown = Set(picks.map(\.placeId))
        // No cap: "More options" pages through every eligible place, best first.
        let extras = ranker.rank(candidates: candidates, places: details, limit: .max).filter { !shown.contains($0.placeId) }
        pages = picks.isEmpty ? [] : [picks] + extras.chunked(into: TonightRanker.resultCount)
        pageIndex = 0
        canShowMore = pages.count > 1
        let later = picks.isEmpty ? ranker.openingLater(candidates: candidates, places: details) : []
        if picks.isEmpty, !later.isEmpty {
            // Everything that fits is closed now: show what opens next instead of a dead end.
            openingLaterMode = true
            pages = [later]
            canShowMore = false
            state = .loaded(later)
        } else if picks.isEmpty {
            openingLaterMode = false
            if reportAnalytics {
                var props: [String: Any] = [
                    "vibe": vibe.rawValue,
                    "candidates": candidates.count,
                    "details_loaded": details.count,
                    "has_location": origin != nil
                ]
                // How many loaded places fit each vibe at all (ignoring open hours).
                for v in TonightVibe.allCases {
                    props["saved_\(v.rawValue)"] = details.values.filter { TonightCategoryClassifier.fit($0, vibe: v) > 0 }.count
                }
                Analytics.track(.tonightEmpty, props)
            }
            state = .empty(candidates.isEmpty
                ? "Save a few places (or follow friends) and Mesa will pick for you."
                : "Nothing from your saves fits right now. Try another vibe.")
        } else {
            openingLaterMode = false
            state = .loaded(picks)
        }
        if reportAnalytics {
            Analytics.track(.tonightResultsShown, [
                "vibe": vibe.rawValue,
                "count": picks.count,
                "candidates": candidates.count,
                "has_location": origin != nil
            ])
        }
    }

    /// Waits briefly for a location fix so picks can be ranked by distance.
    private func currentLocation() async -> CLLocation? {
        locationManager.requestLocationPermission()
        for _ in 0..<12 {
            if let location = locationManager.currentLocation { return location }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        return locationManager.currentLocation
    }

    // MARK: - Group pick

    /// Creates a group pick from the current picks, opens the share sheet with the link, and shows the live vote.
    /// Falls back to sharing the places as plain links if group picks are not available on the server yet.
    func startGroupPick() async {
        let picks = self.picks
        guard !picks.isEmpty, !isSharing else { return }
        isSharing = true
        defer { isSharing = false }

        let names = picks.map(\.place.name)
        do {
            let pickId = try await groupPickService.createPick(placeIds: picks.map(\.placeId), title: vibe.headline)
            Analytics.track(.groupPickCreated, ["vibe": vibe.rawValue, "count": picks.count])
            guard let url = groupPickService.shareURL(pickId: pickId) else { return }
            let text = "Where should we go? Tap to vote: \(names.joined(separator: ", "))"
            // Swap to the live vote first so the share sheet sits on top of it, not on the closing Tonight sheet.
            PresentationService.shared.present(.groupPick(pickId: pickId))
            try? await Task.sleep(nanoseconds: 700_000_000)
            shareService.presentShareSheet(with: [text, url])
        } catch {
            print("⚠️ [Tonight] Group pick unavailable, sharing places instead: \(error)")
            let lines = picks.compactMap { pick -> String? in
                guard let url = shareService.generateShareURL(for: pick.place) else { return pick.place.name }
                return "\(pick.place.name): \(url.absoluteString)"
            }
            let text = "Where should we go tonight?\n" + lines.joined(separator: "\n")
            shareService.presentShareSheet(with: [text])
        }
    }
}

// MARK: - Planned group pick (future date, ranked top 3)

/// A place offered in the "Plan for later" screen.
struct PlanCandidate: Identifiable, Equatable {
    let placeId: String
    let place: DetailPlace
    var id: String { placeId.lowercased() }
}

extension TonightViewModel {
    /// Smart suggestions for a plan: Tonight's ranked picks first (any open state), then the most-saved
    /// places in the circle. The first 3 are preselected by the planner.
    var planSuggestions: [PlanCandidate] {
        var seen = Set<String>()
        var out: [PlanCandidate] = []
        for pick in pagesFlattened where seen.insert(pick.placeId.lowercased()).inserted {
            out.append(PlanCandidate(placeId: pick.placeId, place: pick.place))
        }
        for c in candidatesBySaves where seen.insert(c.placeId.lowercased()).inserted {
            if let place = detailsFor(c.placeId) { out.append(PlanCandidate(placeId: c.placeId, place: place)) }
            if out.count >= 8 { break }
        }
        return Array(out.prefix(8))
    }

    /// Searches every loaded save (yours and friends') by name or address.
    func searchSaved(_ query: String) -> [PlanCandidate] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return [] }
        return candidatesBySaves.compactMap { c -> PlanCandidate? in
            guard let place = detailsFor(c.placeId) else { return nil }
            let hay = (place.name + " " + (place.address ?? "")).lowercased()
            return hay.contains(q) ? PlanCandidate(placeId: c.placeId, place: place) : nil
        }
        .prefix(20).map { $0 }
    }

    /// Creates the planned pick, swaps to the live ranking sheet, then opens the share sheet with the link.
    func createPlannedPick(title: String, placeIds: [String], eventAt: Date?, decideAt: Date?) async -> Bool {
        guard placeIds.count >= 2, !isSharing else { return false }
        isSharing = true
        defer { isSharing = false }
        do {
            let pickId = try await groupPickServiceForPlan.createPlannedPick(
                placeIds: placeIds, title: title, eventAt: eventAt, decideAt: decideAt)
            Analytics.track(.groupPickCreated, ["mode": "planned", "count": placeIds.count, "has_date": eventAt != nil])
            guard let url = groupPickServiceForPlan.shareURL(pickId: pickId) else { return true }
            var text = "Help pick where we go"
            if let eventAt {
                text += " \(eventAt.formatted(.dateTime.weekday(.wide).hour().minute()))"
            }
            text += ". Rank your top 3:"
            PresentationService.shared.present(.groupPick(pickId: pickId))
            try? await Task.sleep(nanoseconds: 700_000_000)
            PlaceShareService().presentShareSheet(with: [text, url])
            return true
        } catch {
            print("⚠️ [Tonight] Planned group pick unavailable: \(error)")
            return false
        }
    }
}

#if DEBUG
extension TonightViewModel {
    /// Screenshot mode: loads the top picks' thumbnails up front, drops places whose photo is missing or dead, and re-ranks.
    fileprivate func verifyScreenshotThumbnails() async {
        guard ScreenshotPrivacy.isActive, let userId = userSession.currentUserId else { return }
        ScreenshotReadiness.shared.beginJob()
        defer { ScreenshotReadiness.shared.endJob() }
        let ranker = TonightRanker(vibe: vibe, origin: origin, currentUserId: userId, friendNames: friendNames)
        let wide = ranker.rank(candidates: candidates, places: details, limit: 40)
        let rejected = await withTaskGroup(of: String?.self, returning: Set<String>.self) { group in
            for pick in wide {
                let id = pick.placeId.lowercased()
                let url = TonightPlaceThumbnail.storedPhotoURL(for: pick.place)
                group.addTask { await Self.thumbnailLoads(url) ? nil : id }
            }
            var out = Set<String>()
            for await id in group { if let id { out.insert(id) } }
            return out
        }
        screenshotRejectedPlaceIds.formUnion(rejected)
        rerank(reportAnalytics: false)
    }

    /// True when the place has a stored photo that loads at the thumbnail size (leaving it in the image cache).
    nonisolated private static func thumbnailLoads(_ url: URL?) async -> Bool {
        guard let url else { return false }
        let size = await TonightPlaceThumbnail.requestSize(72)
        return await ImageCacheService.shared.fetchImage(for: url, targetSize: size) != nil
    }
}
#endif
