//
//  LightweightProfileListSection.swift
//  loc
//
//  Staff Engineer Refactor: Removed GeometryReader anti-pattern that caused
//  lists to disappear/reappear during scrolling in LazyVGrid.
//
//  Key insight: Use aspectRatio(1, contentMode: .fit) for square sizing
//  instead of runtime geometry measurement.
//
//  Created by Claude on 1/20/25.
//

import SwiftUI

// MARK: - Main List Section Component
struct LightweightProfileListSection: View {
    let list: LightweightPlaceList
    let places: [LightweightPlace]
    let allLists: [LightweightPlaceList]
    let currentIndex: Int
    let placeCount: Int
    @Binding var placeColors: [UUID: Color]
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 8) {
                ListCardImage(list: list, places: places, placeColors: $placeColors)

                ListCardInfo(
                    list: list,
                    totalPlaceCount: placeCount
                )
            }
        }
        .buttonStyle(PlainButtonStyle())
        .accessibilityIdentifier("profile.lists.row")
    }
}

// MARK: - List Card Image
/// Square image card for list preview - NO GeometryReader needed!
/// Uses aspectRatio(1, ...) for stable sizing in LazyVGrid.
private struct ListCardImage: View {
    let list: LightweightPlaceList
    let places: [LightweightPlace]
    @Binding var placeColors: [UUID: Color]

    var body: some View {
        ZStack {
            if ListCoverImageResolver.customCoverURL(list.image) != nil || list.preview_photos?.isEmpty == false || !places.isEmpty {
                ListCoverCollage(previewPhotos: list.preview_photos, places: places, placeColors: $placeColors, seed: list.list_id, listName: list.name, userImageURL: list.image)
            } else {
                ListCoverPlaceholder(seed: list.list_id, name: list.name)
            }
        }
        .aspectRatio(3.0/4.0, contentMode: .fit)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .shadow(color: .black.opacity(0.08), radius: 6, x: 0, y: 3)
    }
}

// MARK: - Empty List Card
private struct EmptyListCard: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 24))
                .foregroundColor(.gray.opacity(0.5))
            
            Text("No places yet")
                .font(.caption)
                .foregroundColor(.gray)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGray6))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.gray.opacity(0.2), lineWidth: 1)
        )
    }
}

// MARK: - List Card Info
private struct ListCardInfo: View {
    let list: LightweightPlaceList
    let totalPlaceCount: Int
    
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(list.name)
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundColor(.primary)
                .lineLimit(1)
            
            if list.isSavedByMe {
                SharedByIndicator(
                    ownerName: list.owner_name,
                    ownerPhotoUrl: list.owner_photo_url,
                    prefix: "Saved from"
                )
                .accessibilityIdentifier("profile.lists.savedFrom")
            } else if list.isSharedWithMe, let ownerName = list.owner_name {
                SharedByIndicator(
                    ownerName: ownerName,
                    ownerPhotoUrl: list.owner_photo_url,
                    collaboratorPhotos: list.collaborator_photos
                )
            } else {
                SharedWithIndicator(
                    collaboratorPhotos: list.collaborator_photos,
                    collaboratorCount: list.collaborator_count ?? 0,
                    placeCount: totalPlaceCount
                )
            }
        }
    }
}

// MARK: - Photo Collage
/// Shows up to 3 photos in a collage layout.
/// Uses flexible layout - fills available space without explicit dimensions.
struct ListPhotoCollage: View {
    let places: [LightweightPlace]
    @Binding var placeColors: [UUID: Color]
    
    var body: some View {
        Group {
            switch places.count {
            case 0:
                ListCoverPlaceholder(seed: "empty", showsGlyph: false)
                
            case 1:
                CollagePhotoView(place: places[0], placeColors: $placeColors)
                
            case 2:
                HStack(spacing: 0) {
                    CollagePhotoView(place: places[0], placeColors: $placeColors)
                    CollagePhotoView(place: places[1], placeColors: $placeColors)
                }
                
            default:
                // 3+ photos: 2 stacked left, 1 tall right
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        CollagePhotoView(place: places[0], placeColors: $placeColors)
                        CollagePhotoView(place: places[1], placeColors: $placeColors)
                    }
                    CollagePhotoView(place: places[2], placeColors: $placeColors)
                }
            }
        }
    }
}

// MARK: - Collage Photo View
/// Individual photo in the collage with reactive external thumbnail loading
struct CollagePhotoView: View {
    let place: LightweightPlace
    @Binding var placeColors: [UUID: Color]
    @ObservedObject var externalMetadataCache = ExternalMetadataCache.shared
    
    private var placeColor: Color {
        let hash = place.place_id.hashValue
        let hue = Double(abs(hash) % 360) / 360.0
        return Color(hue: hue, saturation: 0.6, brightness: 0.8)
    }
    
    var body: some View {
        // Base color that fills available space
        Rectangle()
            .fill(placeColor)
            .overlay(photoOverlay)
            .clipped()
    }
    
    @ViewBuilder
    private var photoOverlay: some View {
        if let contentUrl = place.content_url,
           let thumbnailURL = externalMetadataCache.getCachedThumbnailUrl(for: contentUrl) {
            CachedAsyncImage(url: URL(string: thumbnailURL), targetSize: CGSize(width: 160, height: 160)) {
                Color.gray.opacity(0.3)
            }
            .aspectRatio(contentMode: .fill)
        } else if let photoUrl = place.latest_review_photo, let url = URL(string: photoUrl) {
            CachedAsyncImage(url: url, targetSize: CGSize(width: 160, height: 160)) {
                Color.gray.opacity(0.3)
            }
            .aspectRatio(contentMode: .fill)
        } else if let contentUrl = place.content_url {
            // No cached thumbnail yet - show placeholder while fetching
            Color.gray.opacity(0.3)
                .onAppear {
                    if externalMetadataCache.getCachedMetadata(for: contentUrl) == nil {
                        Task {
                            _ = await ExternalMetadataCache.shared.getMetadata(for: contentUrl)
                        }
                    }
                }
        } else if let thumbUrl = place.thumbnail_url, let url = URL(string: thumbUrl) {
            CachedAsyncImage(url: url, targetSize: CGSize(width: 160, height: 160)) {
                Color.gray.opacity(0.3)
            }
            .aspectRatio(contentMode: .fill)
        }
    }
}

// MARK: - Lightweight Place Preview Card
/// Displays a place preview with photo and name overlay with reactive external thumbnail loading
struct LightweightPlacePreviewCard: View {
    let place: LightweightPlace
    @Binding var placeColors: [UUID: Color]
    var height: CGFloat = 80
    
    @EnvironmentObject var selectedPlaceVM: SelectedPlaceViewModel
    @Environment(\.presentationMode) var presentationMode
    @ObservedObject var externalMetadataCache = ExternalMetadataCache.shared
    
    private var placeColor: Color {
        let hash = place.place_id.hashValue
        let hue = Double(abs(hash) % 360) / 360.0
        return Color(hue: hue, saturation: 0.6, brightness: 0.8)
    }
    
    private var cornerRadius: CGFloat {
        height < 80 ? 6 : 8
    }
    
    var body: some View {
        ZStack(alignment: .bottom) {
            // Background with photo
            Rectangle()
                .fill(placeColor)
                .frame(height: height)
                .overlay(photoContent)
                .clipped()
            
            // Gradient overlay for text readability
            LinearGradient(
                gradient: Gradient(colors: [
                    Color.black.opacity(0.0),
                    Color.black.opacity(0.1),
                    Color.black.opacity(0.2),
                    Color.black.opacity(1.0)
                ]),
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: height)
            
            // Text overlay
            VStack(alignment: .leading, spacing: 2) {
                Text(place.name)
                    .font(.caption2)
                    .fontWeight(.semibold)
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .multilineTextAlignment(.leading)
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: height)
        .clipped()
        .cornerRadius(cornerRadius)
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius)
                .stroke(Color.gray.opacity(0.2), lineWidth: 1)
        )
    }
    
    @ViewBuilder
    private var photoContent: some View {
        if let contentUrl = place.content_url,
           let thumbnailURL = ExternalMetadataCache.shared.getCachedThumbnailUrl(for: contentUrl) {
            AsyncImage(url: URL(string: thumbnailURL)) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(maxWidth: .infinity, maxHeight: height)
                        .clipped()
                case .failure:
                    EmptyView()
                case .empty:
                    Color.gray.opacity(0.3)
                        .onAppear {
                            // Only fetch if not already cached
                            if ExternalMetadataCache.shared.getCachedMetadata(for: contentUrl) == nil {
                                Task {
                                    _ = await ExternalMetadataCache.shared.getMetadata(for: contentUrl)
                                }
                            }
                        }
                @unknown default:
                    EmptyView()
                }
            }
        } else if let photoUrl = place.latest_review_photo, let url = URL(string: photoUrl) {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(maxWidth: .infinity, maxHeight: height)
                        .clipped()
                case .failure:
                    EmptyView()
                case .empty:
                    Color.gray.opacity(0.3)
                @unknown default:
                    EmptyView()
                }
            }
        } else if let contentUrl = place.content_url {
            // No cached thumbnail yet - show placeholder while fetching
            Color.gray.opacity(0.3)
                .onAppear {
                    // Only fetch if not already cached
                    if ExternalMetadataCache.shared.getCachedMetadata(for: contentUrl) == nil {
                        Task {
                            _ = await ExternalMetadataCache.shared.getMetadata(for: contentUrl)
                        }
                    }
                }
        } else if let thumbUrl = place.thumbnail_url, let url = URL(string: thumbUrl) {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(maxWidth: .infinity, maxHeight: height)
                        .clipped()
                case .failure:
                    EmptyView()
                case .empty:
                    Color.gray.opacity(0.3)
                @unknown default:
                    EmptyView()
                }
            }
        }
    }
}
