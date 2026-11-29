//
//  ExplorePlaceDestinationView.swift
//  loc
//
//  A place page pushed inside the Explore sheet. The page draws its own title row (back chevron
//  inline with the name), so the sheet's strip shows only the grabber.
//

import SwiftUI

/// Place detail page that hides the sheet's strip title and reports a back action to the place title row.
struct ExplorePlaceDestinationView: View {
    let placeId: String
    let onHeader: (TabSheetHeader) -> Void
    let onBack: () -> Void

    var body: some View {
        PlaceDetailViewInNavigation(
            placeId: placeId,
            minSheetHeight: 250,
            shouldAnimateMap: true,
            onBack: onBack
        )
        .onAppear { publishHeader() }
    }

    /// Tells the sheet this destination draws its own title row.
    private func publishHeader() {
        onHeader(TabSheetHeader(
            id: "place-\(placeId)",
            title: "",
            creator: nil,
            detail: nil,
            onBack: onBack,
            onShare: nil,
            hidesStripContent: true
        ))
    }
}
