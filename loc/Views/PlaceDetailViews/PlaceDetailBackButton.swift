//
//  PlaceDetailBackButton.swift
//  loc
//
//  Back chevron placed inline at the left of the place title row when place detail is pushed in the tab sheet.
//

import SwiftUI

struct PlaceDetailBackButton: View {
    let onBack: () -> Void

    var body: some View {
        Button(action: onBack) {
            Image(systemName: "chevron.left")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.primary)
                .frame(width: 30, height: 32)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Back")
        .accessibilityIdentifier("place.detail.back")
    }
}
