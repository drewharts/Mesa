//
//  PlacePostView.swift
//  loc
//
//  Displays a single post in the place feed
//

import SwiftUI

extension URL: @retroactive Identifiable {
    public var id: String { absoluteString }
}

/// Wrapper to make an Int index Identifiable for fullScreenCover(item:).
private struct IdentifiableIndex: Identifiable {
    let id: Int
    var index: Int { id }
}

struct PlacePostView: View {
    let post: PlacePost
    @ObservedObject var viewModel: PlacePostsViewModel

    @EnvironmentObject var profile: ProfileViewModel
    @EnvironmentObject var userProfileNavigationVM: UserProfileNavigationViewModel
    @EnvironmentObject var userSession: UserSession

    @State private var selectedMediaIndex: Int?
    @State private var showCommentsSheet = false
    @State private var currentMediaPage: Int? = 0

    /// Converts selectedMediaIndex to an Identifiable binding for fullScreenCover.
    private var selectedMediaBinding: Binding<IdentifiableIndex?> {
        Binding(
            get: { selectedMediaIndex.map { IdentifiableIndex(id: $0) } },
            set: { selectedMediaIndex = $0?.id }
        )
    }

    /// Full width of the card (list rows have minimal outer padding).
    private var mediaWidth: CGFloat {
        UIScreen.main.bounds.width - 32
    }

    /// Instagram-style 4:5 portrait media.
    private var mediaHeight: CGFloat {
        mediaWidth * 5.0 / 4.0
    }

    private var postPhotos: [UIImage] {
        viewModel.getPhotos(for: post)
    }

    private var loadingState: PlacePhotosViewModel.LoadingState {
        viewModel.getPhotoLoadingState(for: post)
    }

    var body: some View {
        VStack(spacing: 12) {
            // Header: Profile Picture, Name, Timestamp, and Sentiment
            headerSection

            // Post Text (if any)
            if !post.text.isEmpty {
                Text(post.text)
                    .font(.subheadline)
                    .foregroundColor(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onTapGesture { showCommentsSheet = true }
            }

            // Media (photos + videos)
            mediaSection

            // Like + Comment action bar
            actionBarSection
        }
        .padding(.vertical, 12)
        .fullScreenCover(item: selectedMediaBinding) { wrapper in
            FullscreenMediaGalleryView(
                mediaItems: post.allMediaItems,
                initialIndex: wrapper.index
            )
        }
        .sheet(isPresented: $showCommentsSheet) {
            PostCommentsSheet(
                post: post,
                postsViewModel: viewModel
            )
        }
        .onChange(of: viewModel.autoOpenCommentsPostId) { _, postId in
            if postId == post.id {
                showCommentsSheet = true
                viewModel.clearAutoOpenComments()
            }
        }
        .task(id: post.id) {
            if hasMedia, loadingState == .idle {
                viewModel.reloadPhotos(for: post)
            }
        }
    }
    
    // MARK: - Header Section
    
    private var headerSection: some View {
        HStack(alignment: .center, spacing: 12) {
            // Profile Photo
            profilePhoto
            
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text("\(post.userFirstName) \(post.userLastName)")
                        .font(.headline)
                        .foregroundColor(.black)
                    
                    // Sentiment badge
                    if let wouldReturn = post.wouldReturn {
                        sentimentBadge(wouldReturn: wouldReturn)
                    }
                }
                
                Text(formattedTimestamp(post.timestamp))
                    .font(.caption)
                    .foregroundColor(.gray)
            }
            
            Spacer()
        }
    }
    
    @ViewBuilder
    private var profilePhoto: some View {
        if let profilePhoto = viewModel.photosViewModel.profilePhoto(forUserId: post.userId) {
            Image(uiImage: profilePhoto)
                .resizable()
                .scaledToFill()
                .frame(width: 44, height: 44)
                .clipShape(Circle())
                .onTapGesture {
                    navigateToProfile()
                }
        } else if viewModel.photosViewModel.profilePhotoLoadingState(forUserId: post.userId) == .loading {
            ProgressView()
                .frame(width: 44, height: 44)
        } else {
            Image(systemName: "person.circle.fill")
                .resizable()
                .scaledToFit()
                .frame(width: 44, height: 44)
                .foregroundColor(.gray)
        }
    }
    
    private func sentimentBadge(wouldReturn: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: wouldReturn ? "hand.thumbsup.fill" : "hand.thumbsdown.fill")
                .font(.caption2)
            Text(wouldReturn ? "Would go back" : "Wouldn't revisit")
                .font(.caption2)
                .fontWeight(.medium)
        }
        .foregroundColor(wouldReturn ? .green : .red)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(wouldReturn ? Color.green.opacity(0.1) : Color.red.opacity(0.1))
        .cornerRadius(12)
    }
    
    private var actionBarSection: some View {
        PostActionBar(
            commentCount: post.commentCount,
            onCommentTapped: {
                showCommentsSheet = true
            }
        )
    }
    
    // MARK: - Media Section

    private var hasMedia: Bool {
        !post.images.isEmpty || !post.videoUrls.isEmpty
    }

    @ViewBuilder
    private var mediaSection: some View {
        switch loadingState {
        case .loading:
            mediaLoadingView

        case .loaded:
            loadedMediaContent

        case .error:
            mediaErrorView

        case .idle:
            if hasMedia {
                mediaLoadingView
            }
        }
    }

    /// Text-free skeleton at the loaded 4:5 media size, so photos replace it without a layout jump.
    private var mediaLoadingView: some View {
        ShimmerView()
            .frame(width: mediaWidth, height: mediaHeight)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
            .accessibilityIdentifier("place.post.mediaLoading")
    }

    @ViewBuilder
    private var loadedMediaContent: some View {
        let photos = postPhotos

        let totalCount = photos.count + post.videoUrls.count

        if totalCount > 0 {
            ZStack(alignment: .bottom) {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 0) {
                        // Image items (backed by loaded UIImages)
                        ForEach(Array(photos.enumerated()), id: \.offset) { index, photo in
                            imageMediaCell(photo: photo, index: index)
                                .id(index)
                        }
                        // Video items
                        ForEach(Array(post.videoUrls.enumerated()), id: \.element) { index, videoUrlString in
                            let thumbnail = index < post.videoThumbnailUrls.count ? post.videoThumbnailUrls[index] : nil
                            videoMediaCell(urlString: videoUrlString, thumbnailUrlString: thumbnail, videoIndex: index)
                                .id(photos.count + index)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging)
                .scrollPosition(id: $currentMediaPage)
                .frame(width: mediaWidth, height: mediaHeight)

                if totalCount > 1 {
                    HStack(spacing: 6) {
                        ForEach(0..<totalCount, id: \.self) { i in
                            Circle()
                                .fill(i == (currentMediaPage ?? 0) ? Color.white : Color.white.opacity(0.5))
                                .frame(width: 6, height: 6)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color.black.opacity(0.3)))
                    .padding(.bottom, 10)
                    .allowsHitTesting(false)
                }
            }
            .frame(width: mediaWidth, height: mediaHeight)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .frame(maxWidth: .infinity)
        }
    }

    private func imageMediaCell(photo: UIImage, index: Int) -> some View {
        Image(uiImage: photo)
            .resizable()
            .scaledToFill()
            .frame(width: mediaWidth, height: mediaHeight)
            .clipped()
            .contentShape(Rectangle())
            .onTapGesture {
                selectedMediaIndex = index
            }
            .onAppear {
                if index == postPhotos.count - 1 {
                    viewModel.loadMorePhotos(for: post.id, allImageUrls: post.images)
                }
            }
    }

    @ViewBuilder
    private func videoMediaCell(urlString: String, thumbnailUrlString: String?, videoIndex: Int) -> some View {
        if let videoURL = URL(string: urlString) {
            let thumbURL = thumbnailUrlString.flatMap { URL(string: $0) }
            InlineVideoPlayerView(url: videoURL, thumbnailURL: thumbURL) {
                selectedMediaIndex = post.images.count + videoIndex
            }
            .frame(width: mediaWidth, height: mediaHeight)
            .clipped()
        }
    }

    private var mediaErrorView: some View {
        VStack(spacing: 8) {
            HStack {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundColor(.orange)
                Text("Failed to load media")
                    .font(.caption)
                    .foregroundColor(.red)
            }
            Button(action: { viewModel.reloadPhotos(for: post) }) {
                Text("Retry")
                    .font(.caption)
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.blue)
                    .cornerRadius(8)
            }
        }
        .padding()
    }
    
    // MARK: - Helpers
    
    /// Navigates to the post author's profile if it's not the current user.
    private func navigateToProfile() {
        guard let currentUserId = userSession.currentUserId else { return }

        if post.userId != currentUserId {
            userProfileNavigationVM.fetchAndSelectUser(userId: post.userId, currentUserId: currentUserId)
        }
    }
    
    /// Formats a date into a compact relative timestamp string (e.g. "5m", "2h", "3d").
    private func formattedTimestamp(_ date: Date) -> String {
        let now = Date()
        let calendar = Calendar.current
        let components = calendar.dateComponents([.minute, .hour, .day], from: date, to: now)
        
        let minutes = components.minute ?? 0
        let hours = components.hour ?? 0
        let days = components.day ?? 0
        
        // Handle edge cases (future dates or clock skew)
        if days < 0 || hours < 0 || minutes < 0 {
            return "Just now"
        }
        
        if days == 0 && hours == 0 && minutes < 60 {
            return minutes == 0 ? "Just now" : "\(minutes)m"
        } else if days == 0 && hours < 24 {
            return "\(hours)h"
        } else if days > 0 {
            return "\(days)d"
        } else {
            let formatter = DateFormatter()
            formatter.dateStyle = .short
            formatter.timeStyle = .none
            return formatter.string(from: date)
        }
    }
}

