//
//  PlaceDetailInfoRowsView.swift
//  loc
//
//  Compact info rows under the action row: hours (expands inline), address (opens Maps), price and
//  category, and a static map. Every row collapses when its data is missing.
//

import SwiftUI

struct PlaceDetailInfoRowsView: View {
    let place: DetailPlace
    let openStatus: OpenStatus
    let openStatusChangeText: String?
    let categoryText: String?
    let onOpenMaps: () -> Void
    @ObservedObject var viewModel: PlaceDetailRowsViewModel

    private var rows: PlaceDetailInfoRows {
        PlaceDetailInfoRows.make(place: place, status: openStatus, changeText: openStatusChangeText, category: categoryText)
    }

    var body: some View {
        let rows = self.rows
        VStack(alignment: .leading, spacing: 0) {
            if let hours = rows.hours {
                PlaceHoursRow(
                    hours: hours,
                    isExpanded: viewModel.isHoursExpanded,
                    week: viewModel.weekHours(for: place.openHours),
                    onToggle: { viewModel.toggleHours() }
                )
                separator
            }
            if let address = rows.address {
                PlaceInfoRowView(text: address, trailingSystemImage: "arrow.up.right", onTap: onOpenMaps) {
                    Image(systemName: "mappin.and.ellipse").font(.system(size: 14)).foregroundColor(.gray)
                }
                .accessibilityIdentifier("place.detail.address")
                separator
            }
            if let price = rows.price {
                PlaceInfoRowView(text: price, onTap: nil) {
                    Image(systemName: "dollarsign.circle").font(.system(size: 14)).foregroundColor(.gray)
                }
                .accessibilityIdentifier("place.detail.price")
                separator
            }
            if rows.hasMap {
                PlaceMapSnapshotView(viewModel: viewModel.mapSnapshot, onTap: onOpenMaps)
                    .padding(.top, 8)
            }
        }
        .task(id: place.id) { await viewModel.load(for: place) }
    }

    /// Hairline between rows.
    private var separator: some View {
        Rectangle()
            .fill(Color(.separator).opacity(0.6))
            .frame(height: 0.5)
    }
}
