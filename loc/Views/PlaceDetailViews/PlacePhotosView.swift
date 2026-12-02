//
//  PlacePhotosView.swift
//  loc
//
//  Created by Andrew Hartsfield II on 1/10/25.
//

import SwiftUI
import CoreLocation

struct PlacePhotosView: View {
    @ObservedObject var viewModel: PlacePhotosViewModel

    let onPhotoTapped: ([String], Int) -> Void
    /// `.horizontal` is a single scrolling row (used under the hours pill so the collage does not bury the rest of the sheet).
    var layout: ModernPhotoGallery.Layout = .collage

    @State private var fullscreenVideoURL: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if viewModel.place != nil {
                switch viewModel.photoLoadingState {
                case .idle, .loading, .loaded:
                    photoGalleryContent

                case .error(let error):
                    Text("Failed to load photos: \(error.localizedDescription)")
                        .frame(maxWidth: .infinity)
                        .padding()
                        .foregroundColor(.red)
                }
            }
        }
        .onAppear {
            viewModel.loadInitialExternalReviewPhotos()
        }
        .fullScreenCover(item: $fullscreenVideoURL) { url in
            FullscreenVideoPlayerView(url: url)
        }
    }

    // MARK: - Photo Gallery Content

    @ViewBuilder
    private var photoGalleryContent: some View {
        let allItems = viewModel.combinedPhotoItems
        let displayItems = Array(allItems.prefix(10))
        let overflowCount = max(0, allItems.count - 10)

        if !displayItems.isEmpty {
            ModernPhotoGallery(
                items: displayItems,
                onImageTapped: { index in
                    let allURLs = viewModel.combinedPhotoURLs
                    onPhotoTapped(allURLs, index)
                },
                onVideoTapped: { videoUrlString in
                    fullscreenVideoURL = URL(string: videoUrlString)
                },
                overflowCount: overflowCount,
                onDeletePhoto: { item in
                    Task {
                        await viewModel.deleteExternalReviewPhoto(url: item.url)
                    }
                },
                layout: layout,
                photosViewModel: viewModel
            )
        } else if viewModel.isAnyPhotosLoading {
            photoShimmerPlaceholder
        }
    }

    // MARK: - Shimmer Placeholder

    /// Text-free skeleton with the same tile geometry as the loaded gallery, so photos replace it without a layout jump.
    @ViewBuilder
    private var photoShimmerPlaceholder: some View {
        if layout == .horizontal {
            HStack(spacing: ModernPhotoGallery.tileSpacing) {
                ForEach(0..<3, id: \.self) { _ in
                    ShimmerView()
                        .frame(width: ModernPhotoGallery.stripTileWidth, height: ModernPhotoGallery.stripHeight)
                        .clipShape(RoundedRectangle(cornerRadius: ModernPhotoGallery.tileCornerRadius))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: ModernPhotoGallery.stripHeight)
            .clipped()
            .accessibilityHidden(true)
            .accessibilityIdentifier("place.detail.photos.loading")
        } else {
            ShimmerView()
                .frame(maxWidth: .infinity)
                .frame(height: 280)
                .clipShape(RoundedRectangle(cornerRadius: ModernPhotoGallery.tileCornerRadius))
                .accessibilityHidden(true)
                .accessibilityIdentifier("place.detail.photos.loading")
        }
    }

    // MARK: - Empty State View

    private var emptyStateView: some View {
        VStack(spacing: 16) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 48))
                .foregroundColor(.gray.opacity(0.5))

            Text("No photos yet")
                .font(.subheadline)
                .foregroundColor(.gray)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

// MARK: - Preview
#Preview {
    let photosViewModel = PlacePhotosViewModel()

    // Create a mock place with all properties
    let mockPlace: DetailPlace = {
        var place = DetailPlace()
        place.name = "Sample Restaurant"
        place.address = "123 Main St"
        place.coordinate = CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194)
        return place
    }()

    // Set place data on refactored ViewModel
    photosViewModel.setPlace(mockPlace)

    return PlacePhotosView(
        viewModel: photosViewModel,
        onPhotoTapped: { urls, index in
            print("Tapped photo at index: \(index)")
        }
    )
    .padding()
}
