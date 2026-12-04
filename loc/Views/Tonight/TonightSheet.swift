//
//  TonightSheet.swift
//  loc
//
//  "Where should we go?" opened as its own sheet by the "Tonight" push notification. From the Explore tab the
//  same picks are swapped into the Explore sheet instead (ExploreTonightDestinationView). This sheet only
//  adds a close header, the Plan for later form and an in-sheet place peek around TonightPicksView.
//

import SwiftUI

struct TonightSheet: View {
    @StateObject private var viewModel: TonightViewModel
    @State private var showPlanner = false
    let onOpenPlace: (DetailPlace) -> Void
    @Environment(\.dismiss) private var dismiss

    init(userSession: UserSession, locationManager: LocationManager, onOpenPlace: @escaping (DetailPlace) -> Void) {
        _viewModel = StateObject(wrappedValue: TonightViewModel(userSession: userSession, locationManager: locationManager))
        self.onOpenPlace = onOpenPlace
    }

    @State private var peekPlace: DetailPlace?

    var body: some View { analyticsBody.analyticsScreen("Tonight") }

    private var analyticsBody: some View {
        NavigationStack {
            stackRoot
                .toolbar(.hidden, for: .navigationBar)
        }
    }

    @ViewBuilder private var stackRoot: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            TonightPicksView(viewModel: viewModel, onSelectPlace: { peekPlace = $0 }, onPlan: { showPlanner = true })
        }
        .padding(.top, 16)
        .task { await viewModel.loadIfNeeded() }
        .sheet(isPresented: $showPlanner) { PlanGroupPickView(viewModel: viewModel) }
        .placePeek($peekPlace, source: "tonight", onShowOnMap: onOpenPlace)
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.vibe.headline)
                    .font(.title2.weight(.bold))
                Text(viewModel.hasLocation ? "From your & your friends' saves nearby" : "From your & your friends' saves")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 18))
                    .foregroundColor(.primary)
                    .frame(width: 44, height: 44)
            }
        }
        .padding(.horizontal, 20)
    }
}
