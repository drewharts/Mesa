//
//  ExpandableSummaryText.swift
//  loc
//
//  The place summary clamped to two lines; tapping toggles the full text. A subtle "more" shows
//  only when the text really is truncated.
//

import SwiftUI

struct ExpandableSummaryText: View {
    let text: String

    private let collapsedLineLimit: Int = 2

    @State private var isExpanded = false
    @State private var fullHeight: CGFloat = 0
    @State private var clampedHeight: CGFloat = 0

    /// True when the clamped text is shorter than the full text.
    private var isTruncated: Bool { fullHeight > clampedHeight + 1 }

    var body: some View {
        Button { isExpanded.toggle() } label: {
            VStack(alignment: .leading, spacing: 2) {
                summary
                if isTruncated {
                    Text(isExpanded ? "less" : "more")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.gray)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.2), value: isExpanded)
        .accessibilityIdentifier("place.detail.summary")
        .accessibilityHint(isTruncated ? (isExpanded ? "Shows less" : "Shows the full summary") : "")
    }

    /// The visible text, with hidden copies measuring its clamped and full heights.
    private var summary: some View {
        Text(text)
            .font(.footnote)
            .foregroundColor(.black)
            .lineSpacing(0)
            .lineLimit(isExpanded ? nil : collapsedLineLimit)
            .fixedSize(horizontal: false, vertical: true)
            .background(measure(lineLimit: collapsedLineLimit) { clampedHeight = $0 })
            .background(measure(lineLimit: nil) { fullHeight = $0 })
    }

    /// Invisible copy of the text at a line limit that reports its height.
    private func measure(lineLimit: Int?, onChange: @escaping (CGFloat) -> Void) -> some View {
        Text(text)
            .font(.footnote)
            .lineSpacing(0)
            .lineLimit(lineLimit)
            .fixedSize(horizontal: false, vertical: true)
            .hidden()
            .background(GeometryReader { proxy in
                Color.clear
                    .onAppear { onChange(proxy.size.height) }
                    .onChange(of: proxy.size.height) { _, height in onChange(height) }
            })
    }
}
