//
//  SheetHeights.swift
//  loc
//
//  The one place that decides how high the map's bottom sheets open. Both the system list sheet
//  (`ListSheetDetent.half`) and the Explore / Trips tab sheet (`TabSheetDetent.medium` and `.root`) rest here.
//  The map-pin place detail sheet (`PlaceDetailSheetDetent.pin`) uses `placeFromPinFraction`.
//

import CoreGraphics

enum SheetHeights {
    /// Fraction of the screen (list sheet) or map area (tab sheet) covered at the middle detent. Lower shows more map.
    static let mediumFraction: CGFloat = 0.42

    /// Fraction of the tab sheet's container (the map area between the status bar and the tab bar) covered by the Explore
    /// root. The container is about 0.81 of the screen and the sheet runs under the tab bar, so this rests at about 60% of the screen.
    static let exploreRootFraction: CGFloat = 0.605

    /// Fraction of the screen covered by the place detail sheet when it is opened from a map pin (or search).
    /// Compact so the pin stays visible above the sheet. This is the default resting height; the user can drag up to large.
    /// Content loading must not change it. Distinct from `mediumFraction`, which is for lists and place pages inside Explore.
    static let placeFromPinFraction: CGFloat = 0.29
}
