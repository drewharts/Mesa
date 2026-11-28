//
//  PlaceDetailMetricsKey.swift
//  loc
//
//  PreferenceKey carrying the place detail content metrics (scroll content height from the content
//  stack, strip height from the media strip) up to the view that reports them to the host sheet.
//

import SwiftUI

struct PlaceDetailMetricsKey: PreferenceKey {
    static let defaultValue: PlaceDetailContentMetrics = .zero

    /// Merges reports field by field; each field is only set by one reporter, so the larger value wins.
    static func reduce(value: inout PlaceDetailContentMetrics, nextValue: () -> PlaceDetailContentMetrics) {
        let next = nextValue()
        value = PlaceDetailContentMetrics(
            contentHeight: max(value.contentHeight, next.contentHeight),
            stripHeight: max(value.stripHeight, next.stripHeight)
        )
    }
}

extension View {
    /// Reports this view's height as the place detail content height.
    func reportsPlaceDetailContentHeight() -> some View {
        background(
            GeometryReader { proxy in
                Color.clear.preference(
                    key: PlaceDetailMetricsKey.self,
                    value: PlaceDetailContentMetrics(contentHeight: proxy.size.height, stripHeight: 0)
                )
            }
        )
    }
}
