//
//  TabSheetDetent.swift
//  loc
//
//  The resting heights of the Explore / Trips / Profile bottom sheet that sits over the map.
//

import CoreGraphics

/// Where the tab sheet rests: a bit under half the map area (a list, Tonight or a place is on top), about 60% of the screen
/// (the Explore root), or nearly full.
enum TabSheetDetent: CaseIterable {
    case medium
    case root
    case large

    /// Fraction of the available map area the sheet covers at this detent.
    var fraction: CGFloat {
        switch self {
        case .medium: return SheetHeights.mediumFraction
        case .root: return SheetHeights.exploreRootFraction
        case .large: return 1
        }
    }

    /// Sheet height inside a container of the given height.
    func height(in containerHeight: CGFloat) -> CGFloat {
        containerHeight * fraction
    }
}
