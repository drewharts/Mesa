//
//  RestaurantDetailView.swift (PlaceDetailView)
//  loc
//
//  Created by Andrew Hartsfield II on 11/8/24.
//
//  Data-Driven: Drives ViewModel updates via .onChange() instead of ViewModel observing other ViewModels
//

import SwiftUI

struct PlaceDetailView: View {
    let minSheetHeight: CGFloat

    @State private var selectedImageIndex: Int?
    @State private var showPhotoGallery = false
    @State private var galleryPhotoURLs: [String] = []
    @State private var galleryPresentationCount = 0
    @State private var showNoPhoneNumberAlert = false
    @State private var showListSelection = false
    @State private var showCreatePost = false
    @State private var showCreatePlace = false
    @State private var listSelectionViewModel: PlaceListSelectionViewModel?
    @State private var tripSelectionViewModel: PlaceTripSelectionViewModel?
    @State private var tabsViewModel: PlaceDetailTabsViewModel?

    @EnvironmentObject var profile: ProfileViewModel
    @EnvironmentObject var selectedPlaceVM: SelectedPlaceViewModel
    @EnvironmentObject var locationManager: LocationManager
    @EnvironmentObject var userProfileNavigationViewModel: UserProfileNavigationViewModel
    @EnvironmentObject var userSession: UserSession
    @EnvironmentObject var detailPlaceViewModel: DetailPlaceViewModel

    init(minSheetHeight: CGFloat) {
        self.minSheetHeight = minSheetHeight
    }

    var body: some View { analyticsBody.analyticsScreen("Place") }

    @ViewBuilder private var analyticsBody: some View {
        NavigationView {
            ZStack {
                mainContent
                photoGalleryOverlay
            }
            .navigationBarHidden(true)
        }
        .accessibilityIdentifier("place.detail")
    }

    // MARK: - Subviews

    /// The main content area containing loading state or tabs view.
    @ViewBuilder
    private var mainContent: some View {
        VStack(spacing: 16) {
            if let place = selectedPlaceVM.selectedPlace {
                if let tabsViewModel = tabsViewModel {
                    tabsContent(viewModel: tabsViewModel)
                } else {
                    // Show place header with loading state while ViewModel initializes
                    placeLoadingView(place: place)
                }
            } else {
                loadingView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color(.systemBackground))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("place.detail")
        .ignoresSafeArea(edges: [.bottom, .horizontal])
        .onAppear(perform: handleAppear)
        .alert(isPresented: $showNoPhoneNumberAlert) {
            noPhoneNumberAlert
        }
        .sheet(isPresented: $showListSelection, onDismiss: handleListSelectionDismiss) {
            listSelectionSheetContent
        }
        .sheet(isPresented: $showCreatePost) {
            createPostSheetContent
        }
        .sheet(isPresented: $showCreatePlace) {
            createPlaceSheetContent
        }
        .onChange(of: showListSelection) { _, newValue in
            handleListSelectionChanged(newValue)
        }
        .modifier(PlaceChangeHandler(
            tabsViewModel: $tabsViewModel,
            selectedPlaceVM: selectedPlaceVM,
            profile: profile,
            locationManager: locationManager
        ))
        .modifier(FavoritesChangeHandler(
            tabsViewModel: $tabsViewModel,
            favoritesVM: profile.favoritesViewModel
        ))
        .modifier(ExternalContentChangeHandler(
            tabsViewModel: $tabsViewModel,
            selectedPlaceVM: selectedPlaceVM,
            profile: profile,
            externalContentVM: profile.externalContentViewModel
        ))
    }

    /// Loading indicator shown when no place is selected yet. Same layout as the loaded
    /// place page so the sheet does not reflow when the place arrives.
    private var loadingView: some View {
        placeContentSkeleton(title: nil)
    }

    /// Loading view that reserves the same header, hours, and photo-strip space as
    /// `PlaceDetailTabsView`, so content crossfades in place instead of shoving down.
    private func placeLoadingView(place: DetailPlace) -> some View {
        placeContentSkeleton(title: place.displayName)
    }

    /// Skeleton that mirrors `PlaceDetailTabsView`: title row, info/hours row, photo strip,
    /// then info placeholders. No ABOUT/FEED tabs (that layout no longer exists).
    private func placeContentSkeleton(title: String?) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .top, spacing: 8) {
                    Group {
                        if let title, !title.isEmpty {
                            Text(title)
                                .font(.largeTitle)
                                .fontWeight(.bold)
                                .foregroundColor(.black)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            SkeletonBlock(width: 180, height: 34, cornerRadius: 6)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Image(systemName: "bookmark")
                        .font(.title3)
                        .foregroundColor(.gray.opacity(0.4))
                        .frame(width: 32, height: 32)
                        .padding(.top, 2)
                    Image(systemName: "square.and.arrow.up")
                        .font(.title3)
                        .foregroundColor(.gray.opacity(0.4))
                        .frame(width: 32, height: 32)
                        .padding(.top, 2)
                    Image(systemName: "note.text")
                        .font(.title3)
                        .foregroundColor(.gray.opacity(0.4))
                        .frame(width: 32, height: 32)
                        .padding(.top, 2)
                }
                .padding(.bottom, 3)

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        SkeletonBlock(width: 80, height: 16, cornerRadius: 4)
                        SkeletonBlock(width: 60, height: 16, cornerRadius: 4)
                    }
                    SkeletonBlock(width: 150, height: 24, cornerRadius: 12)
                }
                .padding(.bottom, 10)

                HStack(spacing: 8) {
                    SkeletonBlock(width: ModernPhotoGallery.stripTileWidth, height: ModernPhotoGallery.stripHeight, cornerRadius: 12)
                    SkeletonBlock(width: ModernPhotoGallery.stripTileWidth, height: ModernPhotoGallery.stripHeight, cornerRadius: 12)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: ModernPhotoGallery.stripHeight)
                .padding(.bottom, 12)

                VStack(alignment: .leading, spacing: 12) {
                    SkeletonBlock(width: 140, height: 18, cornerRadius: 4)
                    SkeletonBlock(height: 72, cornerRadius: 4)
                    HStack(spacing: 8) {
                        SkeletonBlock(width: 150, height: 36, cornerRadius: 18)
                        SkeletonBlock(width: 90, height: 36, cornerRadius: 18)
                        SkeletonBlock(width: 70, height: 36, cornerRadius: 18)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    /// The place detail tabs view with all callbacks configured.
    @ViewBuilder
    private func tabsContent(viewModel: PlaceDetailTabsViewModel) -> some View {
        PlaceDetailTabsView(
            viewModel: viewModel,
            showNoPhoneNumberAlert: $showNoPhoneNumberAlert,
            onPhotoTapped: handlePhotoTapped,
            onAddToList: { showListSelection = true },
            onAddReview: { showCreatePost = true },
            onCreatePlace: { showCreatePlace = true },
            onPlaceChanged: handlePlaceNavigation
        )
        .environmentObject(userProfileNavigationViewModel)
        .environmentObject(detailPlaceViewModel)
    }

    /// Photo gallery overlay shown when viewing photos in fullscreen.
    @ViewBuilder
    private var photoGalleryOverlay: some View {
        if showPhotoGallery, let selectedIndex = selectedImageIndex {
            PinterestPhotoGalleryView(
                photoURLs: galleryPhotoURLs,
                initialIndex: selectedIndex,
                isPresented: $showPhotoGallery
            )
            .id(galleryPresentationCount)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.opacity)
            .zIndex(100)
        }
    }

    // MARK: - Sheet Content

    /// Content for the list selection sheet.
    @ViewBuilder
    private var listSelectionSheetContent: some View {
        if let selectedPlace = selectedPlaceVM.selectedPlace,
           let viewModel = listSelectionViewModel {
            ListSelectionSheet(
                viewModel: viewModel,
                place: selectedPlace,
                listsVM: profile.listsViewModel,
                isPresented: $showListSelection,
                tripSelectionViewModel: tripSelectionViewModel
            )
        } else {
            Text("No place selected")
        }
    }

    /// Content for the create post sheet.
    @ViewBuilder
    private var createPostSheetContent: some View {
        if let selectedPlace = selectedPlaceVM.selectedPlace {
            CreatePostView(
                place: selectedPlace,
                userId: userSession.currentUserId ?? "",
                profilePhotoUrl: profile.user?.profilePhotoURL?.absoluteString ?? "",
                userFirstName: profile.user?.firstName ?? "",
                userLastName: profile.user?.lastName ?? ""
            )
            .environmentObject(selectedPlaceVM)
            .presentationDetents([.medium, .large])
            .presentationContentInteraction(.resizes)
            .presentationDragIndicator(.visible)
        } else {
            Text("No place selected")
        }
    }

    /// Content for the create place sheet (shown for dropped pin coordinates).
    @ViewBuilder
    private var createPlaceSheetContent: some View {
        if let coordinate = selectedPlaceVM.selectedPlace?.coordinate {
            CreatePlacePopupView(coordinate: coordinate) { name, description in
                if let userId = profile.user?.id {
                    let generatedId = UUID().uuidString
                    selectedPlaceVM.createNewPlace(
                        idString: generatedId,
                        name: name,
                        description: description,
                        coordinate: coordinate,
                        userId: userId,
                        profileVM: profile,
                        detailPlaceVM: detailPlaceViewModel
                    )
                }
            }
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
        }
    }

    // MARK: - Alerts

    /// Alert shown when a place has no phone number.
    private var noPhoneNumberAlert: Alert {
        Alert(
            title: Text("Phone Number Not Available"),
            message: Text("No phone number is available for this place."),
            dismissButton: .default(Text("OK"))
        )
    }

    // MARK: - Event Handlers

    /// Handles view appearance - initializes ViewModel and refreshes external content data.
    private func handleAppear() {
        initializeViewModelIfNeeded()
        profile.externalContentViewModel.refreshExternalPlacesAfterImport()

        // Fetch user's external places on-demand so getExternalVideosSync() has data
        Task {
            await profile.fetchUserExternalPlaces()

            // After fetch completes, force external videos update since data is now available
            await MainActor.run {
                guard let place = selectedPlaceVM.selectedPlace else { return }
                let userVideos = profile.externalContentViewModel.getExternalVideosSync(for: place.id.uuidString)
                tabsViewModel?.setExternalVideos(placeVideos: selectedPlaceVM.externalVideos, userVideos: userVideos)
            }
        }
    }

    /// Handles photo tap to show fullscreen gallery.
    private func handlePhotoTapped(photoURLs: [String], index: Int) {
        galleryPhotoURLs = photoURLs
        selectedImageIndex = index
        galleryPresentationCount += 1
        showPhotoGallery = true
    }

    /// Handles navigation to a different place (e.g., after video association change).
    private func handlePlaceNavigation(_ newPlace: DetailPlace) {
        selectedPlaceVM.selectPlaceAndFetchDetails(newPlace, shouldAnimateMap: true)
    }

    /// Handles list selection sheet dismissal.
    private func handleListSelectionDismiss() {
        tabsViewModel?.refreshPlaceListMembership()
        listSelectionViewModel = nil
        tripSelectionViewModel = nil
    }

    /// Handles list selection sheet state changes.
    private func handleListSelectionChanged(_ newValue: Bool) {
        guard newValue, listSelectionViewModel == nil else { return }
        listSelectionViewModel = PlaceListSelectionViewModel(
            profile: profile,
            userSession: userSession
        )
        tripSelectionViewModel = PlaceTripSelectionViewModel()
    }

    // MARK: - ViewModel Initialization

    /// Initializes the ViewModel with data-driven callbacks.
    private func initializeViewModelIfNeeded() {
        guard tabsViewModel == nil else { return }

        let vm = PlaceDetailTabsViewModel(
            userSession: userSession,
            profileVM: profile,
            detailPlaceViewModel: detailPlaceViewModel,
            selectedPlaceVM: selectedPlaceVM
        )

        vm.configureSaversViewModel(userProfileNavigationViewModel: userProfileNavigationViewModel)

        configureInitialData(for: vm)

        tabsViewModel = vm
    }

    /// Configures initial data for the ViewModel.
    private func configureInitialData(for vm: PlaceDetailTabsViewModel) {
        guard let place = selectedPlaceVM.selectedPlace else { return }

        vm.setPlace(place)
        vm.setPosts(selectedPlaceVM.posts, rating: selectedPlaceVM.placeRating)

        let userVideos = profile.externalContentViewModel.getExternalVideosSync(for: place.id.uuidString)
        vm.setExternalVideos(placeVideos: selectedPlaceVM.externalVideos, userVideos: userVideos)

        let loadingState = selectedPlaceVM.postLoadingState(forPlaceId: place.id.uuidString)
        vm.setPostLoadingState(mapLoadingState(loadingState))

        if let currentLocation = locationManager.currentLocation {
            vm.travelTimeViewModel.updateTravelTime(for: place, from: currentLocation.coordinate)
        }
    }

    /// Maps PlacePostsCacheService loading state to PlacePostsViewModel loading state.
    private func mapLoadingState(_ state: PlacePostsCacheService.LoadingState) -> PlacePostsViewModel.LoadingState {
        switch state {
        case .idle:
            return .idle
        case .loading:
            return .loading
        case .loaded:
            return .loaded
        case .error(let error):
            return .error(error)
        }
    }
}
