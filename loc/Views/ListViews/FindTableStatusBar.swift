//
//  FindTableStatusBar.swift
//  loc
//
//  DUMB Component: one line under the chip row while a table search is active. While the search
//  runs it shimmers (no checking/count sentence). When finished it shows the summary and a way
//  back to the full list.
//

import SwiftUI

struct FindTableStatusBar: View {
    var text: String? = nil
    /// Shimmering progress placeholder while the search is running; hides any count sentence.
    var isShimmering: Bool = false
    /// Fraction checked (0...1) shown as a slim bar under the text or shimmer; nil hides it.
    var progress: Double? = nil
    let onExit: () -> Void

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                if isShimmering {
                    Capsule()
                        .fill(SkeletonStyle.base)
                        .frame(height: 12)
                        .frame(maxWidth: 180, alignment: .leading)
                        .shimmering()
                        .accessibilityLabel("Checking tables")
                } else if let text {
                    Text(text)
                        .font(.footnote)
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 8)
                Button("Show all", action: onExit)
                    .font(.footnote.weight(.semibold))
            }
            if let progress {
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
                    .tint(Color.mesaAccent)
                    .scaleEffect(x: 1, y: 0.6, anchor: .center)
                    .animation(.easeInOut(duration: 0.25), value: progress)
                    .accessibilityIdentifier("list.findTable.progress")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 2)
    }
}
