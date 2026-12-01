//
//  ExternalUserLightweightListPopupView.swift
//  loc
//
//  Displays external user's list popup when viewing from the map.
//  Uses ExternalListPopupViewModel for self-contained data loading.
//

import SwiftUI
import Combine

/// Displays an external user's list popup when viewing from the map.
struct ExternalUserLightweightListPopupView: View {
    @StateObject var viewModel: ExternalListPopupViewModel
    let showBackToProfileButton: Bool

    // Environment objects needed to flow through to PlaceDetailViewInNavigation
    @EnvironmentObject var selectedPlaceVM: SelectedPlaceViewModel
    @EnvironmentObject var profile: ProfileViewModel
    @EnvironmentObject var locationManager: LocationManager
    @EnvironmentObject var userProfileNavigationVM: UserProfileNavigationViewModel
    @EnvironmentObject var userSession: UserSession
    @EnvironmentObject var detailPlaceViewModel: DetailPlaceViewModel
    @Environment(\.presentationMode) var presentationMode

    /// Observed for pending place navigation when map annotation is tapped while sheet is open.
    @ObservedObject private var presentationService = PresentationService.shared

    /// Map-first coordination: sheet height, focused place, camera requests.
    @ObservedObject private var sheetVM = ListMapSheetViewModel.shared
    /// Category/neighborhood line data for rows.
    @ObservedObject private var placeMeta = ListPlaceMetaStore.shared

    @State private var navigationPath = NavigationPath()
    @State private var hasInitiallyAppeared = false
    /// "Find a table" action reported by the places list while the button should show in the header; nil hides it.
    @State private var findTableAction: (() -> Void)?

    var body: some View {
        NavigationStack(path: $navigationPath) {
            VStack(spacing: 0) {
                popupHeader
                popupContent
            }
            .navigationBarHidden(true)
            .navigationDestination(for: String.self) { placeId in
                PlaceDetailViewInNavigation(placeId: placeId, minSheetHeight: 250, shouldAnimateMap: true)
                    .id(placeId)
            }
        }
        .onReceive(presentationService.$pendingPlaceNavigation.compactMap { $0 }) { placeId in
            // When a map pin is tapped while the list sheet is open, highlight and scroll to its row.
            // Uses onReceive (Combine) instead of onChange for reliable delivery even when
            // a navigation destination is pushed on the stack.
            presentationService.pendingPlaceNavigation = nil
            handleMapPinTap(placeId)
        }
        .onAppear {
            // Clear navigation path only on the first appearance (when the sheet opens).
            guard !hasInitiallyAppeared else { return }
            hasInitiallyAppeared = true
            navigationPath = NavigationPath()
            sheetVM.beginSession(
                listId: viewModel.currentList.list_id,
                placeCount: viewModel.currentList.place_count,
                isExternal: true,
                source: "external_map_sheet"
            )
        }
        .onDisappear {
            sheetVM.endSession()
        }
        .task {
            await viewModel.loadPlacesIfNeeded()
            sheetVM.fitToPlaces(viewModel.currentPlaces)
            placeMeta.prefetchCities(for: viewModel.currentPlaces)
        }
    }

    // MARK: - Map-First Actions

    /// Tile tap: open the place immediately and focus/center its pin, so the map is on it when details close.
    private func handleRowTap(_ place: LightweightPlace) {
        sheetVM.focus(place: place, source: .row)
        openPlaceDetail(place)
    }

    /// Opens the place page inside the sheet; the page loads and selects its own place.
    /// (A separate fetch-and-select here could land after a later tap and reopen the older place.)
    private func openPlaceDetail(_ place: LightweightPlace) {
        sheetVM.ensureAtLeastHalf()
        navigationPath.append(place.place_id)
    }

    /// Pin tap: scroll to and highlight the row; a second tap on the same pin opens its details.
    /// While a place page is open, a pin tap swaps to that place (previous behavior).
    private func handleMapPinTap(_ placeId: String) {
        let tapped = viewModel.currentPlaces.first {
            $0.place_id.caseInsensitiveCompare(placeId) == .orderedSame
        }
        let isShowingDetail = !navigationPath.isEmpty
        guard let tapped else {
            replaceDetail(with: placeId)
            return
        }
        if isShowingDetail {
            sheetVM.focus(place: tapped, source: .pin)
            replaceDetail(with: tapped.place_id)
        } else if sheetVM.isFocused(tapped.place_id) {
            replaceDetail(with: tapped.place_id)
        } else {
            sheetVM.focus(place: tapped, source: .pin)
        }
    }

    /// Replaces the navigation stack with a single place page.
    private func replaceDetail(with placeId: String) {
        sheetVM.ensureAtLeastHalf()
        var newPath = NavigationPath()
        newPath.append(placeId)
        navigationPath = newPath
    }

    // MARK: - Popup Header

    private var popupHeader: some View {
        let shown = sheetVM.headerPlaceCount(total: viewModel.displayedPlaceCount)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 0) {
                if showBackToProfileButton {
                    backToProfileButton
                        .padding(.vertical, -8)
                }
                Text(viewModel.currentList.name)
                    .font(.title2)
                    .fontWeight(.bold)
                    .foregroundColor(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ListSheetHeaderDetails(
                meta: "\(shown) place\(shown == 1 ? "" : "s")",
                description: viewModel.currentList.description,
                onFindTable: findTableAction
            )
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 10)
    }

    private var backToProfileButton: some View {
        Button(action: {
            presentationMode.wrappedValue.dismiss()
        }) {
            Image(systemName: "xmark")
                .font(.body)
                .foregroundColor(.gray)
                .frame(width: 44, height: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
    }

    // MARK: - Popup Content

    @ViewBuilder
    private var popupContent: some View {
        if viewModel.lists.count > 1 {
            multipleListsTabView
        } else {
            singleListScrollView
        }
    }

    private var multipleListsTabView: some View {
        TabView(selection: Binding(
            get: { viewModel.currentListIndex },
            set: { viewModel.onListIndexChanged($0) }
        )) {
            ForEach(viewModel.lists.indices, id: \.self) { index in
                placesList(
                    places: viewModel.places(forListAt: index),
                    isLoading: viewModel.isLoading(forListAt: index),
                    showAddedBy: viewModel.lists[index].isCollaborative,
                    listId: viewModel.lists[index].list_id
                )
                .tag(index)
            }
        }
        .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))
    }

    private var singleListScrollView: some View {
        placesList(
            places: viewModel.currentPlaces,
            isLoading: viewModel.isLoadingPlaces,
            showAddedBy: viewModel.currentList.isCollaborative,
            listId: viewModel.currentList.list_id
        )
    }

    /// Place rows for one list, wired to the map-first view model.
    private func placesList(places: [LightweightPlace], isLoading: Bool, showAddedBy: Bool, listId: String) -> some View {
        ListPlacesScrollView(
            places: places,
            isLoadingInitial: isLoading,
            isLoadingMore: false,
            showAddedBy: showAddedBy,
            focusedPlaceId: sheetVM.focusedPlaceId,
            scrollRequest: sheetVM.scrollRequest,
            locationText: { placeMeta.location(for: $0) },
            onRowAppear: { placeMeta.requestNeighborhood(for: $0) },
            onLoadMore: {},
            onSelect: { handleRowTap($0) },
            onOpenDetail: { openPlaceDetail($0) },
            onRemove: nil,
            showsTypeFilter: true,
            listId: listId,
            // With several lists paged side by side the header can't tell whose action it holds, so each page keeps its inline button.
            onHeaderFindTable: viewModel.lists.count > 1 ? nil : { findTableAction = $0 }
        )
    }
}
