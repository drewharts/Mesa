//
//  MapTopBar.swift
//  loc
//
//  DUMB Component: floating top row of the map screen — the search pill plus exactly one
//  action button (Places here, the sheet of places in the current map view).
//

import SwiftUI

extension Notification.Name {
    /// Posted by the map's "Places here" button; MapView opens the Places in View sheet.
    static let showPlacesHere = Notification.Name("ShowPlacesHere")
}

/// Search pill with the "Places here" button beside it.
struct MapTopBar: View {
    let onSearchTap: () -> Void
    let onPlacesHereTap: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            MapSearchBar(onTap: onSearchTap)
            Button(action: onPlacesHereTap) {
                HStack(spacing: 6) {
                    Image(systemName: "map")
                        .font(.system(size: 14, weight: .medium))
                    Text("Places here")
                        .font(.system(size: 14, weight: .medium))
                        .lineLimit(1)
                }
                .foregroundColor(.secondary)
                .padding(.horizontal, 12)
                .frame(height: 44)
                .background(.ultraThinMaterial)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Color.gray.opacity(0.3), lineWidth: 1))
                .shadow(radius: 4)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Places here")
            }
            .accessibilityIdentifier("map.placesHere")
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
}
