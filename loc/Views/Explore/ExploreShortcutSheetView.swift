//
//  ExploreShortcutSheetView.swift
//  loc
//
//  Sheet content for the Explore tab's shortcut cards that still open a sheet.
//

import SwiftUI

/// Hosts Fresh finds; opening a place hands off to the caller (which routes to the Map tab).
struct ExploreShortcutSheetView: View {
    @EnvironmentObject var userSession: UserSession

    let shortcut: ExploreShortcut
    let onOpenPlace: (DetailPlace) -> Void

    var body: some View {
        switch shortcut {
        case .freshFinds:
            FreshFindsView(userId: userSession.currentUserId, onShowOnMap: onOpenPlace)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }
}
