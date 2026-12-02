//
//  ExploreUserProfileDestinationView.swift
//  loc
//
//  A profile pushed inside the Explore sheet. The page draws the back chevron
//  inline with the avatar and name, so the sheet's strip shows only the grabber.
//

import SwiftUI

/// Other-user profile page that hides the sheet's strip title and reports a back action to the profile header.
struct ExploreUserProfileDestinationView: View {
    let profile: ProfileData
    let onHeader: (TabSheetHeader) -> Void
    let onBack: () -> Void

    var body: some View {
        ExternalUserProfileViewWrapper(user: profile, onBack: onBack)
            .onAppear { publishHeader() }
    }

    /// Tells the sheet this destination draws its own back chevron and name.
    private func publishHeader() {
        onHeader(.userProfile(id: profile.id, onBack: onBack))
    }
}
