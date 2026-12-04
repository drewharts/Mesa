//
//  SheetHeights.swift
//  loc
//
//  The one place that decides how high the map's bottom sheets open. Both the system list sheet
//  (`ListSheetDetent.half`) and the Explore / Trips tab sheet (`TabSheetDetent.medium` and `.root`) rest here.
//

import CoreGraphics

enum SheetHeights {
    /// Fraction of the screen (list sheet) or map area (tab sheet) covered at the middle detent. Lower shows more map.
    static let mediumFraction: CGFloat = 0.42

    /// Fraction of the tab sheet's container (the map area between the status bar and the tab bar) covered by the Explore
    /// root. The container is about 0.81 of the screen and the sheet runs under the tab bar, so this rests at about 60% of the screen.
    static let exploreRootFraction: CGFloat = 0.605
}
