//
//  ListSheetHeaderDetails.swift
//  loc
//
//  DUMB Component: everything under a list sheet's title row, stacked on one leading edge like Apple Maps guides:
//  a tight meta line (place count, plus creator when known), the description, then the compact "Find a table"
//  button when the list has bookable places. Spacing uses a 4 / 8 / 12 scale so nothing floats.
//

import SwiftUI

struct ListSheetHeaderDetails: View {
    /// Meta line, e.g. "20 places" or "20 places · from Mesa". Truncates at the end, never wraps.
    let meta: String
    var description: String? = nil
    /// Action of the "Find a table" button; nil hides it.
    var onFindTable: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(meta)
                .font(.subheadline)
                .contentTransition(.numericText())
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if let description, !description.isEmpty {
                Text(description)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
            if let onFindTable {
                FindTableButton(onTap: onFindTable)
                    .padding(.top, 12)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
        .animation(.easeInOut(duration: 0.2), value: onFindTable != nil)
    }
}
