//
//  PlaceDetailContentMetrics.swift
//  loc
//
//  What the place detail scroll content measured about itself, reported to whatever hosts it
//  (a system sheet or the tab sheet) so the host can size itself to the content.
//

import CoreGraphics

struct PlaceDetailContentMetrics: Equatable {
    /// Natural height of the scroll content (title row through the last section), 0 until measured.
    var contentHeight: CGFloat = 0
    /// Height of the media strip (0 when there is no media), which the peek detent must show in full.
    var stripHeight: CGFloat = 0

    static let zero: PlaceDetailContentMetrics = PlaceDetailContentMetrics()
}
