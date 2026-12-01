//
//  ListSheetCountRow.swift
//  loc
//
//  DUMB Component: the line under a list sheet's title: the place count on the left and, when the list can be
//  searched for tables, the compact "Find a table" button on the right. Sits below the (possibly wrapping)
//  title row with a fixed gap, so it never overlaps the title.
//

import SwiftUI

struct ListSheetCountRow: View {
    let text: String
    /// Action of the "Find a table" button; nil hides it.
    var onFindTable: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 8) {
            Text(text)
                .font(.caption)
                .contentTransition(.numericText())
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 8)
            if let onFindTable {
                FindTableButton(onTap: onFindTable)
                    .fixedSize()
            }
        }
        .padding(.top, 2)
        .animation(.easeInOut(duration: 0.2), value: onFindTable != nil)
    }
}
