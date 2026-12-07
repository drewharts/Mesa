//
//  PlaceDetailContentSkeleton.swift
//  loc
//
//  Loading layout that mirrors PlaceDetailTabsView: a fixed title row above a
//  scrolling info / photo / about placeholder, so the sheet does not reflow
//  when the real content arrives.
//

import SwiftUI

struct PlaceDetailContentSkeleton: View {
    var title: String? = nil
    var onBack: (() -> Void)? = nil
    @Environment(\.tabSheetDragController) private var tabSheetDrag
    @Environment(\.placeSheetDetentController) private var placeSheetDetent

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
                Section {
                    VStack(alignment: .leading, spacing: 5) {
                        infoPlaceholder
                        photoStripPlaceholder
                        aboutPlaceholder
                    }
                    .padding(.horizontal, PlaceDetailSheetHeaderMetrics.horizontalPadding)
                    .padding(.top, 5)
                } header: {
                    header
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityLabel("Loading place")
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 8) {
            if let onBack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(.primary)
                        .frame(width: 32, height: 34)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Back")
                .accessibilityIdentifier("place.detail.back")
                .padding(.top, 2)
            }

            Group {
                if let title, !title.isEmpty {
                    Text(title)
                        .font(.largeTitle)
                        .fontWeight(.bold)
                        .foregroundColor(.black)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("place.detail.title")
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
        .padding(.horizontal, PlaceDetailSheetHeaderMetrics.horizontalPadding)
        .padding(.top, PlaceDetailSheetHeaderMetrics.topPadding)
        .padding(.bottom, PlaceDetailSheetHeaderMetrics.bottomPadding)
        .frame(minHeight: PlaceDetailSheetHeaderMetrics.topPadding + PlaceDetailSheetHeaderMetrics.minRowHeight)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.systemBackground))
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("place.detail.header")
        .modifier(TabSheetHeaderDragModifier(controller: tabSheetDrag))
        .modifier(PlaceSheetHeaderDragModifier(controller: placeSheetDetent))
    }

    private var infoPlaceholder: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                SkeletonBlock(width: 80, height: 16, cornerRadius: 4)
                SkeletonBlock(width: 60, height: 16, cornerRadius: 4)
            }
            SkeletonBlock(width: 150, height: 24, cornerRadius: 12)
        }
        .padding(.bottom, 10)
    }

    private var photoStripPlaceholder: some View {
        HStack(spacing: 8) {
            SkeletonBlock(width: ModernPhotoGallery.stripTileWidth, height: ModernPhotoGallery.stripHeight, cornerRadius: 12)
            SkeletonBlock(width: ModernPhotoGallery.stripTileWidth, height: ModernPhotoGallery.stripHeight, cornerRadius: 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: ModernPhotoGallery.stripHeight)
        .padding(.bottom, 12)
    }

    private var aboutPlaceholder: some View {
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
}
