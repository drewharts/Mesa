//
//  ExternalVideoView.swift
//  loc
//
//  Created by Mesa on 7/2/25.
//

import SwiftUI

struct ExternalVideoView: View {
    @StateObject private var viewModel: ExternalVideoViewModel
    @EnvironmentObject var userSession: UserSession
    @State private var refreshAttempted: Bool = false
    @State private var isRefreshingThumbnail: Bool = false
    @State private var thumbnailUnavailable: Bool = false
    @State private var showingDeleteConfirmation = false

    // Optional place for navigation instead of opening video
    let associatedPlace: DetailPlace?
    let onNavigateToPlace: ((DetailPlace) -> Void)?
    let onDelete: (() -> Void)?
    let showDeleteOption: Bool

    private let imageSize = CGSize(width: 160, height: 160)
    private let imageCornerRadius: CGFloat = 8

    /// Initializes the external video view with video data and optional navigation callbacks.
    init(externalVideo: ExternalVideo, externalPlaceId: String? = nil, associatedPlace: DetailPlace? = nil, onNavigateToPlace: ((DetailPlace) -> Void)? = nil, onDelete: (() -> Void)? = nil, showDeleteOption: Bool = false) {
        _viewModel = StateObject(wrappedValue: ExternalVideoViewModel(externalVideo: externalVideo, externalPlaceId: externalPlaceId))
        self.associatedPlace = associatedPlace
        self.onNavigateToPlace = onNavigateToPlace
        self.onDelete = onDelete
        self.showDeleteOption = showDeleteOption
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            videoThumbnailButton
            authorInfoSection
        }
        .fullScreenCover(isPresented: $viewModel.showingFullVideo) {
            NavigationView {
                ExternalWebView(embedHTML: viewModel.externalVideo.embedHTML, videoURL: viewModel.externalVideo.url)
                    .navigationBarHidden(true)
                    .ignoresSafeArea()
            }
        }
        .confirmationDialog("Delete Video", isPresented: $showingDeleteConfirmation, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                onDelete?()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Are you sure you want to remove this video from your saved places?")
        }
        .onChange(of: viewModel.externalVideo.thumbnailURL) { oldValue, newValue in
            if oldValue != newValue {
                isRefreshingThumbnail = false
                thumbnailUnavailable = VideoThumbnailURL.parse(newValue) == nil
            }
        }
        .task(id: viewModel.externalVideo.id) {
            if VideoThumbnailURL.parse(viewModel.externalVideo.thumbnailURL) == nil {
                await refreshThumbnailIfNeeded()
            }
        }
    }

    private var videoThumbnailButton: some View {
        ZStack {
            Color(.systemGray6)
                .cornerRadius(12)

            thumbnailContent
        }
        .frame(width: 192, height: 192)
        .contentShape(Rectangle())
        .onTapGesture {
            if let place = associatedPlace, let onNavigate = onNavigateToPlace {
                onNavigate(place)
            } else {
                viewModel.openVideo()
            }
        }
        .onLongPressGesture(minimumDuration: 0.5) {
            if showDeleteOption {
                showingDeleteConfirmation = true
            }
        }
    }

    @ViewBuilder
    private var thumbnailContent: some View {
        if VideoThumbnailURL.parse(viewModel.externalVideo.thumbnailURL) != nil, !thumbnailUnavailable {
            CustomImageLoader(
                urlString: viewModel.externalVideo.thumbnailURL,
                contentMode: .fill,
                frameSize: imageSize,
                cornerRadius: imageCornerRadius,
                showsFailureText: false,
                onFailure: {
                    isRefreshingThumbnail = !refreshAttempted
                    thumbnailUnavailable = refreshAttempted
                    Task { await handleThumbnailLoadFailure() }
                }
            )
            .id("\(viewModel.externalVideo.thumbnailURL)_\(viewModel.externalVideo.id)")

            if isRefreshingThumbnail {
                VideoThumbnailPlaceholder(mode: .loading, size: imageSize, cornerRadius: imageCornerRadius)
            }
        } else if isRefreshingThumbnail || !refreshAttempted {
            VideoThumbnailPlaceholder(mode: .loading, size: imageSize, cornerRadius: imageCornerRadius)
        } else {
            VideoThumbnailPlaceholder(mode: .unavailable, size: imageSize, cornerRadius: imageCornerRadius)
        }
    }

    private var authorInfoSection: some View {
        Text(viewModel.externalVideo.author.username)
            .font(.caption)
            .foregroundColor(.gray)
            .frame(maxWidth: 192, alignment: .leading)
            .lineLimit(1)
    }

    /// Refreshes an empty or failed thumbnail once. If nothing usable comes back, the tile shows a play icon instead of failure copy.
    @MainActor
    private func refreshThumbnailIfNeeded() async {
        guard !refreshAttempted else { return }
        refreshAttempted = true
        isRefreshingThumbnail = true
        let urlBefore = viewModel.externalVideo.thumbnailURL
        await viewModel.refreshThumbnail()
        isRefreshingThumbnail = false
        let urlAfter = viewModel.externalVideo.thumbnailURL
        // A new loadable URL can be shown; the same URL already failed, and an empty URL cannot be loaded.
        thumbnailUnavailable = urlAfter == urlBefore || VideoThumbnailURL.parse(urlAfter) == nil
    }

    @MainActor
    private func handleThumbnailLoadFailure() async {
        let urlBefore = viewModel.externalVideo.thumbnailURL
        if !refreshAttempted {
            await refreshThumbnailIfNeeded()
            let urlAfter = viewModel.externalVideo.thumbnailURL
            if urlAfter != urlBefore, VideoThumbnailURL.parse(urlAfter) != nil {
                thumbnailUnavailable = false
                return
            }
        }
        thumbnailUnavailable = true
        isRefreshingThumbnail = false
    }
}

struct ExternalVideoView_Previews: PreviewProvider {
    static var previews: some View {
        ExternalVideoView(externalVideo: ExternalVideo(
            videoID: "sample123",
            url: "https://www.tiktok.com/t/ZP8hJe4ym/",
            title: "Amazing restaurant in NYC!",
            caption: "Check out this amazing Vietnamese restaurant in NYC! The food is incredible and authentic. #vietnamese #nyc #foodie #restaurant",
            embedHTML: "<blockquote class=\"tiktok-embed\">Sample embed</blockquote>",
            thumbnailURL: "https://example.com/thumbnail.jpg",
            author: ExternalVideoAuthor(
                displayName: "Food Lover",
                url: "https://www.tiktok.com/@foodlover",
                username: "foodlover"
            ),
            hashtags: ["vietnamese", "nyc", "foodie", "restaurant"],
            createdAt: "2025-07-02T23:30:00Z"
        ))
        .padding()
    }
}
