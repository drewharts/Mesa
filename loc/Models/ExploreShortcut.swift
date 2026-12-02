//
//  ExploreShortcut.swift
//  loc
//
//  Feature sheets reachable from the Explore tab's shortcut cards (Tonight is not one: it swaps into the Explore sheet).
//

import Foundation

/// A feature the Explore tab can open in a sheet.
enum ExploreShortcut: String, Identifiable {
    case freshFinds

    var id: String { rawValue }
}
