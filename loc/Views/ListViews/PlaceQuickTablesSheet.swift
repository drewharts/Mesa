//
//  PlaceQuickTablesSheet.swift
//  loc
//
//  Compact sheet for checking live Resy availability for a single restaurant directly from a list tile.
//  Reuses PlaceTimesViewModel and PlaceTimesSection so the cache is shared with the place detail page.
//

import SwiftUI

struct PlaceQuickTablesSheet: View {
    let place: LightweightPlace
    let onOpenPlace: () -> Void

    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel = PlaceTimesViewModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(LightweightPlace.displayName(place.name))
                        .font(.title3.weight(.bold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    Text("Live availability on Resy")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer(minLength: 8)
                Button {
                    dismiss()
                    onOpenPlace()
                } label: {
                    Text("Open place")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(Color.mesaAccent)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("quickTables.openPlace")
            }

            PlaceTimesSection(viewModel: viewModel, showsTitle: false)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 16)
        .presentationDetents([.height(240), .medium])
        .presentationDragIndicator(.visible)
        .task(id: place.place_id) {
            if let lat = place.latitude, let lon = place.longitude {
                PlaceTimeZoneCache.shared.registerCoordinate(placeId: place.place_id, latitude: lat, longitude: lon)
            }
            await viewModel.begin(placeId: place.place_id, provider: "resy")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("quickTables.sheet")
    }
}
