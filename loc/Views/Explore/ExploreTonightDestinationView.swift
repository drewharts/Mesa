//
//  ExploreTonightDestinationView.swift
//  loc
//
//  Tonight's picks pushed inside the Explore sheet: the sheet's content swaps to the picks (its strip shows
//  back + the vibe headline) and a tapped pick pushes the place page onto the same stack, so no second sheet
//  opens. The picks, vibe and scroll position survive the trip into a place and back.
//

import SwiftUI

/// Tonight screen for the Explore stack; the header strip follows the selected vibe.
struct ExploreTonightDestinationView: View {
    @StateObject private var viewModel: TonightViewModel
    @State private var showPlanner = false
    let onOpenPlace: (String) -> Void
    let onHeader: (TabSheetHeader) -> Void
    let onBack: () -> Void

    /// Creates the screen; `onOpenPlace` pushes a pick's place page, `onHeader` publishes the strip header and `onBack` pops.
    init(
        userSession: UserSession,
        locationManager: LocationManager,
        onOpenPlace: @escaping (String) -> Void,
        onHeader: @escaping (TabSheetHeader) -> Void,
        onBack: @escaping () -> Void
    ) {
        _viewModel = StateObject(wrappedValue: TonightViewModel(userSession: userSession, locationManager: locationManager))
        self.onOpenPlace = onOpenPlace
        self.onHeader = onHeader
        self.onBack = onBack
    }

    var body: some View {
        TonightPicksView(
            viewModel: viewModel,
            onSelectPlace: { onOpenPlace($0.id.uuidString) },
            onPlan: { showPlanner = true }
        )
        .task { await viewModel.loadIfNeeded() }
        .sheet(isPresented: $showPlanner) { PlanGroupPickView(viewModel: viewModel) }
        .onAppear { publishHeader() }
        .onChange(of: viewModel.vibe) { _, _ in publishHeader() }
        .analyticsScreen("Tonight")
    }

    /// Sends Tonight's header (back + the vibe's headline) to the sheet's strip.
    private func publishHeader() {
        onHeader(TabSheetHeader(
            id: "tonight",
            title: viewModel.vibe.headline,
            creator: nil,
            detail: nil,
            onBack: onBack,
            onShare: nil
        ))
    }
}
