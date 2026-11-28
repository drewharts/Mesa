//
//  PlaceMediaLayout.swift
//  loc
//
//  Pure sizing rules for the place detail media strip: with 1-3 tiles they split the width evenly
//  (hero / halves / thirds) so nothing is left empty on the right; 4+ tiles scroll horizontally.
//

import CoreGraphics

struct PlaceMediaLayout: Equatable {
    /// Gap between tiles.
    static let spacing: CGFloat = 6
    /// Horizontal inset of the strip on both sides.
    static let horizontalInset: CGFloat = 16
    /// Tile height while the strip scrolls (4+ tiles).
    static let scrollerHeight: CGFloat = 112
    /// Photo / gallery-video tile width while the strip scrolls.
    static let scrollerPhotoWidth: CGFloat = 116
    /// External video tile width while the strip scrolls.
    static let scrollerVideoWidth: CGFloat = 84
    /// Largest tile count that splits the width evenly instead of scrolling.
    static let maxEqualSplitCount: Int = 3

    /// True when tiles scroll horizontally; false when they split the available width.
    let scrolls: Bool
    /// Size of a photo / gallery-video tile.
    let tileSize: CGSize
    /// Width of an external video tile (equals the photo width unless the strip scrolls).
    let videoWidth: CGFloat
    let cornerRadius: CGFloat

    /// Strip height for a tile count: hero 176, two tiles 150, three tiles 130, otherwise 112; 0 when empty.
    static func stripHeight(forCount count: Int) -> CGFloat {
        switch count {
        case ..<1: return 0
        case 1: return 176
        case 2: return 150
        case 3: return 130
        default: return scrollerHeight
        }
    }

    /// Layout for `count` tiles in a strip whose full width (including the insets) is `containerWidth`.
    static func make(count: Int, containerWidth: CGFloat) -> PlaceMediaLayout {
        let height = stripHeight(forCount: count)
        guard count >= 1, count <= maxEqualSplitCount else {
            return PlaceMediaLayout(
                scrolls: true,
                tileSize: CGSize(width: scrollerPhotoWidth, height: scrollerHeight),
                videoWidth: scrollerVideoWidth,
                cornerRadius: 10
            )
        }
        let gaps = spacing * CGFloat(count - 1)
        let width = max(0, (containerWidth - horizontalInset * 2 - gaps) / CGFloat(count))
        return PlaceMediaLayout(scrolls: false, tileSize: CGSize(width: width, height: height), videoWidth: width, cornerRadius: 12)
    }
}
