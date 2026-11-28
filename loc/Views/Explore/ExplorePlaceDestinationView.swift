//
//  ExplorePlaceDestinationView.swift
//  loc
//
//  A place page pushed inside the Explore sheet. The page draws its own title row (back chevron inline),
//  so the sheet's strip shows only the grabber, and the sheet is sized to the page's content.
//

import SwiftUI

/// Place detail page that hides the sheet's strip title and sizes the sheet to its content.
struct ExplorePlaceDestinationView: View {
    let placeId: String
    let onHeader: (TabSheetHeader) -> Void
    let onBack: () -> Void
    /// Reports the page's content height to the sheet (nil when the page leaves the screen).
    let onContentHeight: (CGFloat?) -> Void

    @StateObject private var metrics = PlaceDetailSheetMetrics()

    var body: some View {
        PlaceDetailViewInNavigation(
            placeId: placeId,
            minSheetHeight: 250,
            shouldAnimateMap: true,
            onBack: onBack,
            onContentMetrics: { metrics.report($0) }
        )
        .onAppear {
            publishHeader()
            onContentHeight(metrics.metrics.contentHeight)
        }
        .onDisappear { onContentHeight(nil) }
        .onReceive(metrics.$metrics) { onContentHeight($0.contentHeight) }
    }

    /// Tells the sheet this destination draws its own title row.
    private func publishHeader() {
        onHeader(TabSheetHeader(id: "place-\(placeId)", title: "", creator: nil, detail: nil, onBack: onBack, onShare: nil, isInline: true))
    }
}
