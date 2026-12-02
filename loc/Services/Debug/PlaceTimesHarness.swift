//
//  PlaceTimesHarness.swift
//  loc
//
//  THROWAWAY (verification branch only, DEBUG only): renders the real place detail composition (PlaceInfoSection +
//  PlaceTimesSection + PlaceTimesViewModel + PlaceTimesStore) over a scripted fetcher so the section can be
//  screenshotted on a simulator without the backend endpoint. Activated by the `-PlaceTimesHarness` launch argument;
//  `-PlaceTimesScenario <times|both|loading|passed|none|failed>` picks the script.
//

#if DEBUG
import SwiftUI

/// Counts calls so the "failed" scenario can fail once and then recover on Retry.
private actor HarnessCalls {
    private var count = 0
    func next() -> Int {
        count += 1
        return count
    }
}

private struct HarnessFetcher: PlaceTimesFetching {
    let scenario: String
    private let calls = HarnessCalls()

    init(scenario: String) { self.scenario = scenario }

    func times(placeId: String, selection: PlaceTimesSelection) async throws -> TableAvailabilityResponse {
        let call = await calls.next()
        if scenario == "loading" {
            try? await Task.sleep(nanoseconds: 3_600 * 1_000_000_000)
        }
        try? await Task.sleep(nanoseconds: 600_000_000)
        if scenario == "failed" && call == 1 { throw TableAvailabilityError.failed }
        if scenario == "none" { return Self.response(provider: "resy", times: [], status: .noTables, selection: selection) }
        var base = ["17:30", "18:00", "18:15", "19:00", "19:30", "20:15", "21:00", "21:45", "22:30"]
        if scenario == "passed" { base = ["18:00", "19:30", "21:00"] }
        if selection.partySize > 4 { base = base.enumerated().filter { $0.offset % 2 == 0 }.map(\.element) }
        let resy = PlaceTimesHarnessView.entry(provider: "resy", times: base, selection: selection, status: .available)
        if scenario == "both" {
            let ot = PlaceTimesHarnessView.entry(provider: "opentable", times: ["18:45", "20:30"], selection: selection, status: .available)
            return TableAvailabilityResponse(checked: 2, places: [resy, ot])
        }
        return TableAvailabilityResponse(checked: 1, places: [resy])
    }

    private static func response(provider: String, times: [String], status: TableAvailabilityStatus,
                                 selection: PlaceTimesSelection) -> TableAvailabilityResponse {
        let entry = PlaceTimesHarnessView.entry(provider: provider, times: times, selection: selection, status: status)
        return TableAvailabilityResponse(checked: 1, places: [entry])
    }
}

struct PlaceTimesHarnessView: View {
    @StateObject private var viewModel: PlaceTimesViewModel
    private let place: DetailPlace
    private let link: ReservationLink

    init() {
        let scenario = UserDefaults.standard.string(forKey: "PlaceTimesScenario") ?? "times"
        let calendar = Calendar.current
        let hour = scenario == "passed" ? 23 : 17
        let clock = calendar.date(bySettingHour: hour, minute: scenario == "passed" ? 0 : 12, second: 0, of: Date()) ?? Date()
        let store = PlaceTimesStore(service: HarnessFetcher(scenario: scenario), now: { clock })
        _viewModel = StateObject(wrappedValue: PlaceTimesViewModel(store: store, now: { clock }, calendar: calendar))
        var mock = DetailPlace()
        mock.name = "Carbone"
        mock.description = "Red-sauce Italian with tableside theatrics, a chaotic dining room and a spicy rigatoni worth the wait."
        mock.rating = 4.6
        mock.userRatingsTotal = 5120
        mock.phone = "(212) 254-3000"
        mock.websiteUrl = "https://example.com"
        place = mock
        link = ReservationLink(provider: "resy", url: "https://resy.com/cities/new-york-ny/venues/carbone")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("Carbone").font(.title2.bold())
                Text("Italian, Greenwich Village").font(.subheadline).foregroundColor(.secondary)
                    .padding(.bottom, 8)
                PlaceInfoSection(place: place, showsWriteReview: false, reservation: link)
                PlaceTimesSection(viewModel: viewModel)
                Divider()
                Text("Insights and reviews continue below.").font(.footnote).foregroundColor(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.top, 70)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.white.ignoresSafeArea())
        .task { await viewModel.begin(placeId: "harness", provider: "resy") }
    }

    /// One scripted provider entry.
    static func entry(provider: String, times: [String], selection: PlaceTimesSelection, status: TableAvailabilityStatus) -> PlaceTableAvailability {
        let day = selection.dateString()
        let slots = times.map { TableSlot(time: $0, type: "Dining Room") }
        return PlaceTableAvailability(placeId: "harness", provider: provider, slots: slots,
                                      bookingURL: "https://resy.com/cities/new-york-ny/venues/carbone?date=\(day)&seats=\(selection.partySize)",
                                      status: status)
    }
}
#endif
