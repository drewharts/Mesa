//
//  ExploreFeaturedCityCard.swift
//  loc
//
//  DUMB Component: Compact "Other cities" tile for a featured Hardest Tables list.
//

import SwiftUI

/// Small city tile in the featured "Other cities" row. Tapping opens that city's list (no Find a table button).
struct ExploreFeaturedCityCard: View {
    let config: FeaturedListConfig
    let photoURLs: [String]
    var isOpening: Bool = false
    let onOpen: () -> Void

    var body: some View {
        Button(action: { if !isOpening { onOpen() } }) {
            ZStack(alignment: .bottomLeading) {
                ListCoverView(
                    seed: config.listId,
                    name: config.title,
                    placePhotoURLs: photoURLs,
                    cellSize: ExploreCoverMetrics.city
                )
                LinearGradient(colors: [.black.opacity(0.05), .black.opacity(0.7)], startPoint: .top, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 2) {
                    Text(config.cityName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text("Hardest Tables")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.85))
                }
                .padding(10)
                if isOpening {
                    ProgressView().tint(.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(width: ExploreCoverMetrics.city.width, height: ExploreCoverMetrics.city.height)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .shadow(color: .black.opacity(0.08), radius: 6, x: 0, y: 3)
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(config.title)
        .accessibilityIdentifier("explore.featured.other")
    }
}
