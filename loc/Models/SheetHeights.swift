//
//  SheetHeights.swift
//  loc
//
//  The one place that decides how high the map's bottom sheets open. Both the system list sheet
//  (`ListSheetDetent.half`) and the Explore / Trips / Profile tab sheet (`TabSheetDetent.medium`) rest here.
//

import CoreGraphics

enum SheetHeights {
    /// Fraction of the screen (list sheet) or map area (tab sheet) covered at the middle detent. Lower shows more map.
    static let mediumFraction: CGFloat = 0.42
}
