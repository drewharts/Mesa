//
//  PlaceMapSnapshotView.swift
//  loc
//
//  Full-width static map with a pin at the place; tapping opens Maps. Rendered only once the
//  snapshot image exists.
//

import SwiftUI

struct PlaceMapSnapshotView: View {
    @ObservedObject var viewModel: PlaceMapSnapshotViewModel
    let onTap: () -> Void

    var body: some View {
        if let image = viewModel.image {
            Button(action: onTap) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: PlaceMapSnapshotViewModel.height)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open in Maps")
            .accessibilityIdentifier("place.detail.mapSnapshot")
        }
    }
}
