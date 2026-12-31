//
//  AboutTabContent.swift
//  loc
//
//  Created by Cursor on 1/22/25.
//  Refactored to use proper MVVM with child components
//

import SwiftUI
import UIKit

struct AboutTabContent: View {
    // MARK: - Primary ViewModel (Coordinator)
    @ObservedObject var viewModel: AboutTabViewModel
    
    // MARK: - Still needed for child components (temporary)
    @EnvironmentObject var profile: ProfileViewModel
    @EnvironmentObject var userSession: UserSession
    
    /// Callback when user taps Write a Review
    let onAddPost: () -> Void

    /// Callback when user changes a video's place association - parent should navigate to new place
    var onPlaceChanged: ((DetailPlace) -> Void)?

    /// Whether a manual refresh is currently in progress
    var isRefreshing: Bool = false

    /// Callback to manually refresh place data
    var onRefresh: (() -> Void)? = nil

    // MARK: - View-Owned Presentation State
    @State private var showingNoteSheet = false
    @StateObject private var insightsViewModel = PlaceInsightsViewModel()
    @StateObject private var reservationViewModel = ReservationViewModel()
    @StateObject private var placeTimesViewModel = PlaceTimesViewModel()
    @StateObject private var damnlinesWaitViewModel = DamnlinesWaitViewModel()
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // NOTE: CustomPlaceCreatorView moved to PlaceDetailTabsView type row
            // Photos are rendered above this stack (under the hours pill) by PlaceDetailTabsView.

            // Live open tables right at the top when the place supports inline times.
            PlaceTimesSection(viewModel: placeTimesViewModel)

            // Rating, summary, Reserve/Website/Call. Write a Review is placed after Videos.
            if let place = viewModel.place {
                PlaceInfoSection(
                    place: place,
                    isRefreshing: isRefreshing,
                    onRefresh: onRefresh,
                    onAddPost: onAddPost,
                    showsWriteReview: false,
                    takeText: insightsViewModel.take,
                    reservation: reservationViewModel.link,
                    onReserveTapped: { reservationViewModel.trackTap() },
                    waitInfo: damnlinesWaitViewModel.info
                )
            }

            PlaceInsightsSection(viewModel: insightsViewModel)
                .padding(.bottom, 12)
            
            PlaceNoteDisplayView(
                viewModel: viewModel.notesViewModel,
                onEditTapped: { showingNoteSheet = true }
            )
            
            if viewModel.wouldReturnStats.hasData {
                WouldReturnScaleView(stats: viewModel.wouldReturnStats)
            }

            ExternalVideosSection(
                viewModel: viewModel.externalVideosViewModel,
                placeId: viewModel.placeId,
                selectedPlace: viewModel.place,
                onPlaceChanged: onPlaceChanged,
                showsFlagging: false
            )
            .environmentObject(profile)
            .environmentObject(userSession)

            // HoldToReviewButton sets place.detail.writeReview on the button itself; setting it here
            // would override the confirmation card's own identifiers.
            HoldToReviewButton(place: viewModel.place, onTap: onAddPost)
                .padding(.top, 15)
                .padding(.bottom, 12)

            if viewModel.externalVideosViewModel.hasVideos, let place = viewModel.place {
                PlaceFlaggingView(
                    place: place,
                    videos: viewModel.externalVideosViewModel.videos,
                    onPlaceChanged: onPlaceChanged
                )
                .environmentObject(profile)
                .padding(.top, 15)
            }
        }
        .task(id: viewModel.placeId) {
            await insightsViewModel.load(placeId: viewModel.placeId)
            viewModel.placePhotosViewModel.markInsightsFinished(
                placeId: viewModel.placeId,
                urls: insightsViewModel.priorityPhotoURLs
            )
        }
        .task(id: viewModel.placeId) {
            await reservationViewModel.load(placeId: viewModel.placeId, place: viewModel.place)
        }
        .task(id: viewModel.placeId) {
            await damnlinesWaitViewModel.load(placeId: viewModel.placeId)
        }
        .task(id: viewModel.placeId) {
            await reservationViewModel.loadTimesProvider(placeId: viewModel.placeId)
        }
        .task(id: "\(viewModel.placeId)|\(reservationViewModel.timesProvider(forPlaceId: viewModel.placeId) ?? "")") {
            await placeTimesViewModel.begin(placeId: viewModel.placeId,
                                            provider: reservationViewModel.timesProvider(forPlaceId: viewModel.placeId))
        }
        .onReceive(insightsViewModel.$priorityPhotoURLs) { urls in
            viewModel.placePhotosViewModel.priorityPhotoURLs = urls
        }
        .sheet(isPresented: $showingNoteSheet) {
            PlaceNoteSheetView(viewModel: viewModel.notesViewModel)
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
    }
}

// MARK: - Preview (Much Simpler!)
#Preview {
    let services = ServiceContainer.shared
    let locationManager = LocationManager()
    
    let detailPlaceVM = DetailPlaceViewModel(
        placeService: services.placeService,
        userService: services.userService
    )
    
    let selectedPlaceVM = SelectedPlaceViewModel(
        locationManager: locationManager,
        postService: services.postService,
        placeService: services.placeService,
        userService: services.userService,
        imageService: services.imageService,
        detailPlaceViewModel: detailPlaceVM
    )
    
    let userSession = UserSession(
        userService: services.userService,
        locationManager: locationManager,
        detailPlaceVM: detailPlaceVM
    )
    
    let profileVM = ProfileViewModel(
        userSession: userSession,
        userService: services.userService,
        detailPlaceViewModel: detailPlaceVM,
        imageService: services.imageService,
        placeService: services.placeService,
        postService: services.postService,
        locationManager: locationManager,
        deepLinkManager: services.deepLinkManager,
        deepLinkViewModel: nil
    )
    
    // Create child ViewModels (all fully refactored - no ViewModel dependencies)
    let externalVideosVM = ExternalVideosViewModel()
    let photosVM = PlacePhotosViewModel()
    let customPlaceCreatorVM = CustomPlaceCreatorViewModel(
        placeService: services.placeService
    )
    let notesVM = NotesTabViewModel(userSession: userSession)

    // Create coordinator ViewModel (fully refactored - no ViewModel dependencies)
    let aboutVM = AboutTabViewModel(
        externalVideosViewModel: externalVideosVM,
        placePhotosViewModel: photosVM,
        customPlaceCreatorViewModel: customPlaceCreatorVM,
        notesViewModel: notesVM
    )

    var mockPlace = DetailPlace()
    mockPlace.name = "Sample Restaurant"
    mockPlace.description = "A cozy Italian restaurant."
    mockPlace.rating = 4.5
    mockPlace.userRatingsTotal = 234

    // Set place data on refactored ViewModels
    aboutVM.setPlace(mockPlace)
    photosVM.setPlace(mockPlace)
    notesVM.setPlace(mockPlace)

    return AboutTabContent(
        viewModel: aboutVM,
        onAddPost: { print("Add post tapped") }
    )
    .environmentObject(profileVM)
    .environmentObject(userSession)
    .padding()
}
