//
//  PlaceDetailSheetSizing.swift
//  loc
//
//  Pure detent math for the place detail system sheet: the peek detent always shows the media
//  strip, and the large detent never exceeds the content (no empty white space) or 800pt.
//

import CoreGraphics

struct PlaceDetailSheetSizing: Equatable {
    /// Tallest the large detent may be.
    static let maxLargeHeight: CGFloat = 800
    /// Minimum gap between the peek and a content-sized large detent.
    static let minimumGrowth: CGFloat = 60
    /// A content-sized large detent this close to the peek is dropped (it would look like a duplicate detent).
    static let duplicateTolerance: CGFloat = 40
    /// Sheet height not used by the scroll content: drag indicator plus the bottom safe area.
    static let chrome: CGFloat = 56
    /// Everything above the strip at the peek detent (drag indicator, title, meta line): 240 peek - 112 strip.
    static let peekChromeAboveStrip: CGFloat = 128

    let peek: CGFloat
    /// Large detent height, nil when only the peek detent should be offered.
    let large: CGFloat?

    /// Tallest detent offered.
    var largestHeight: CGFloat { large ?? peek }

    /// Sizes the detents from the default peek height and what the content measured (unmeasured content keeps 800).
    static func make(basePeek: CGFloat, metrics: PlaceDetailContentMetrics) -> PlaceDetailSheetSizing {
        let peek = min(peekHeight(basePeek: basePeek, stripHeight: metrics.stripHeight), maxLargeHeight)
        guard metrics.contentHeight > 0 else { return PlaceDetailSheetSizing(peek: peek, large: maxLargeHeight) }
        let wanted = metrics.contentHeight + chrome
        if wanted - peek < duplicateTolerance { return PlaceDetailSheetSizing(peek: peek, large: nil) }
        let large = min(max(wanted, peek + minimumGrowth), maxLargeHeight)
        return PlaceDetailSheetSizing(peek: peek, large: large)
    }

    /// Peek height: the default, raised when a tall strip (hero / halves) would not fit in it.
    static func peekHeight(basePeek: CGFloat, stripHeight: CGFloat) -> CGFloat {
        guard stripHeight > 0 else { return basePeek }
        return max(basePeek, peekChromeAboveStrip + stripHeight)
    }
}
