//
//  PlaceMediaStripView.swift
//  loc
//
//  Strip of place photos and videos shown near the top of place detail (1-3 tiles split the width, more scroll).
//  Tiles that fail to load are hidden; the whole strip collapses when there is nothing to show.
//

import SwiftUI

struct PlaceMediaStripView: View {
    @ObservedObject var viewModel: PlaceMediaStripViewModel
    @EnvironmentObject var userSession: UserSession

    let placeId: String
    /// Opens the fullscreen photo gallery with every photo URL and the tapped index.
    let onPhotoTapped: ([String], Int) -> Void

    @State private var fullscreenVideoURL: URL?
    @State private var photoToDelete: PlaceMediaStripItem?

    private let tileSpacing: CGFloat = PlaceMediaLayout.spacing
    /// Tile count the loading shimmer is laid out for (the middle size, so the jump to real tiles is small).
    private let loadingTileCount: Int = 3

    var body: some View {
        let content = viewModel.content
        Group {
            if !content.items.isEmpty {
                strip(content)
            } else if viewModel.showsLoadingPlaceholder {
                loadingStrip
            }
        }
        .padding(.top, 2)
        .preference(
            key: PlaceDetailMetricsKey.self,
            value: PlaceDetailContentMetrics(contentHeight: 0, stripHeight: reportedHeight(for: content))
        )
        .onAppear { viewModel.loadInitialMedia() }
        .fullScreenCover(item: $fullscreenVideoURL) { url in
            FullscreenVideoPlayerView(url: url)
        }
        .alert("Delete Photo", isPresented: deleteAlertBinding) {
            Button("Delete", role: .destructive) { confirmDeletePhoto() }
            Button("Cancel", role: .cancel) { photoToDelete = nil }
        } message: {
            Text("This photo will be permanently removed.")
        }
    }

    // MARK: - Strip

    /// Height reported to the host sheet: the real strip height, or the shimmer's while loading.
    private func reportedHeight(for content: PlaceMediaStripContent) -> CGFloat {
        if !content.items.isEmpty { return PlaceMediaLayout.stripHeight(forCount: content.items.count) }
        return viewModel.showsLoadingPlaceholder ? PlaceMediaLayout.stripHeight(forCount: loadingTileCount) : 0
    }

    /// Tiles laid out for their count: 1-3 split the width evenly, more scroll horizontally.
    private func strip(_ content: PlaceMediaStripContent) -> some View {
        GeometryReader { proxy in
            let layout = PlaceMediaLayout.make(count: content.items.count, containerWidth: proxy.size.width)
            Group {
                if layout.scrolls {
                    ScrollView(.horizontal, showsIndicators: false) { tiles(content, layout: layout) }
                } else {
                    tiles(content, layout: layout)
                }
            }
            .frame(width: proxy.size.width, alignment: .leading)
        }
        .frame(height: PlaceMediaLayout.stripHeight(forCount: content.items.count))
        .accessibilityIdentifier("place.detail.mediaStrip")
    }

    /// The row of tiles with the strip's horizontal inset.
    private func tiles(_ content: PlaceMediaStripContent, layout: PlaceMediaLayout) -> some View {
        LazyHStack(spacing: tileSpacing) {
            ForEach(Array(content.items.enumerated()), id: \.element.id) { index, item in
                tile(for: item, in: content, layout: layout)
                    .onAppear { viewModel.loadMoreIfNeeded(at: index, itemCount: content.items.count) }
            }
        }
        .padding(.horizontal, PlaceMediaLayout.horizontalInset)
    }

    /// Renders the tile for a strip item according to what it opens.
    @ViewBuilder
    private func tile(for item: PlaceMediaStripItem, in content: PlaceMediaStripContent, layout: PlaceMediaLayout) -> some View {
        switch item.kind {
        case .externalVideo(let videoID):
            if let video = viewModel.externalVideo(withID: videoID) {
                externalVideoTile(video, item: item, layout: layout)
            }
        case .galleryVideo(let url):
            photoTile(item, layout: layout, onTap: { fullscreenVideoURL = URL(string: url) })
        case .photo(let galleryIndex):
            photoTile(item, layout: layout, onTap: { onPhotoTapped(content.photoURLs, galleryIndex) })
                .contextMenu {
                    if item.source == .externalReview {
                        Button(role: .destructive) { photoToDelete = item } label: {
                            Label("Delete Photo", systemImage: "trash")
                        }
                    }
                }
        }
    }

    /// Photo or gallery-video tile that hides itself when its image fails.
    private func photoTile(_ item: PlaceMediaStripItem, layout: PlaceMediaLayout, onTap: @escaping () -> Void) -> some View {
        PlaceMediaStripPhotoTile(
            item: item,
            size: layout.tileSize,
            cornerRadius: layout.cornerRadius,
            onTap: onTap,
            onLoadFailed: { viewModel.reportFailure(of: item) }
        )
        .accessibilityIdentifier("place.detail.mediaStrip.photo")
    }

    /// External video tile with play badge that hides itself when its thumbnail is unavailable.
    private func externalVideoTile(_ video: ExternalVideo, item: PlaceMediaStripItem, layout: PlaceMediaLayout) -> some View {
        ExternalVideoView(
            externalVideo: video,
            externalPlaceId: video.externalPlaceId,
            onDelete: { Task { await deleteVideo(video) } },
            showDeleteOption: video.savedByUserId == userSession.currentUserId,
            compactSize: CGSize(width: layout.videoWidth, height: layout.tileSize.height),
            onThumbnailUnavailable: { viewModel.reportFailure(of: item) }
        )
        .id("video_\(video.videoID)")
        .accessibilityIdentifier("place.detail.mediaStrip.video")
    }

    // MARK: - Loading

    /// Shimmer tiles that reserve the strip's height while media loads.
    private var loadingStrip: some View {
        GeometryReader { proxy in
            let layout = PlaceMediaLayout.make(count: loadingTileCount, containerWidth: proxy.size.width)
            HStack(spacing: tileSpacing) {
                ForEach(0..<loadingTileCount, id: \.self) { _ in
                    ShimmerView()
                        .frame(width: layout.tileSize.width, height: layout.tileSize.height)
                        .clipShape(RoundedRectangle(cornerRadius: layout.cornerRadius))
                }
            }
            .padding(.horizontal, PlaceMediaLayout.horizontalInset)
        }
        .frame(height: PlaceMediaLayout.stripHeight(forCount: loadingTileCount))
        .accessibilityHidden(true)
    }

    // MARK: - Deletion

    private var deleteAlertBinding: Binding<Bool> {
        Binding(get: { photoToDelete != nil }, set: { if !$0 { photoToDelete = nil } })
    }

    /// Deletes the photo pending confirmation.
    private func confirmDeletePhoto() {
        guard let item = photoToDelete else { return }
        photoToDelete = nil
        Task { await viewModel.deletePhoto(item) }
    }

    /// Deletes a video the current user saved.
    private func deleteVideo(_ video: ExternalVideo) async {
        guard let userId = userSession.currentUserId else { return }
        await viewModel.deleteVideo(video, placeId: placeId, userId: userId)
    }
}
