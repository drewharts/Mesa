//
//  PlaceInfoRowView.swift
//  loc
//
//  One compact tappable info row (icon, text, optional trailing chevron) shared by the hours, address
//  and price rows on place detail. Owns the row's height, font and padding.
//

import SwiftUI

struct PlaceInfoRowView<Leading: View>: View {
    let text: String
    var trailingSystemImage: String?
    let onTap: (() -> Void)?
    @ViewBuilder let leading: () -> Leading

    var body: some View {
        if let onTap {
            Button(action: onTap) { rowContent }
                .buttonStyle(.plain)
        } else {
            rowContent
        }
    }

    private var rowContent: some View {
        HStack(spacing: 10) {
            leading()
                .frame(width: 18)
            Text(text)
                .font(.system(size: 15))
                .foregroundColor(.primary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
            if let trailingSystemImage {
                Image(systemName: trailingSystemImage)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.gray)
            }
        }
        .frame(minHeight: 40)
        .contentShape(Rectangle())
    }
}
