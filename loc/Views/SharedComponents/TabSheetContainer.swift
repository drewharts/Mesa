//
//  TabSheetContainer.swift
//  loc
//
//  DUMB Component: a bottom sheet laid over the map (Google/Apple Maps style) that hosts a tab's
//  content. It rests at the medium or large detent chosen by `TabSheetViewModel`, can be dragged
//  between them by dragging its fixed header strip (grabber + compact title; or all the way down to dismiss it), and slides
//  out of view when not presented. The strip never scrolls, so dragging it can't be mistaken for scrolling the content. It is
//  not a system sheet, so the tab bar stays visible and the map's own sheets are unaffected.
//

import SwiftUI

struct TabSheetContainer<Content: View>: View {
    @ObservedObject var viewModel: TabSheetViewModel
    let isPresented: Bool
    /// Compact title shown in the fixed header strip under the grabber.
    let title: String
    /// When true and a destination is pushed (`viewModel.pushedHeader`), the strip shows that header instead of `title`.
    var showsPushedHeader: Bool = false
    /// Screen-space y of the tab bar's top edge (0 if not yet measured); content is kept clear of everything below it.
    var tabBarTop: CGFloat = 0
    /// Called when the user drags the sheet down far enough to hide it completely.
    let onDismiss: () -> Void
    @ViewBuilder let content: () -> Content

    @GestureState private var dragTranslation: CGFloat = 0

    private let cornerRadius: CGFloat = 24
    private let minimumHeight: CGFloat = 60
    private let headerHeight: CGFloat = 60
    private let pushedDetailHeaderHeight: CGFloat = 90
    /// Strip height when the destination draws its own title row: just the grabber and a comfortable drag area.
    private let inlineHeaderHeight: CGFloat = 30
    private let bottomMargin: CGFloat = 24
    /// Tab bar height plus home-indicator area, used until the bar's position has been measured.
    private let fallbackBarClearance: CGFloat = 96

    var body: some View {
        GeometryReader { proxy in
            sheet(containerHeight: proxy.size.height, bottomInset: bottomInset(containerBottom: proxy.frame(in: .global).maxY))
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottom)
        }
        .clipped()
    }

    // MARK: - Subviews

    /// Returns how far the content's bottom edge must be raised so it ends above the tab bar, plus a margin.
    private func bottomInset(containerBottom: CGFloat) -> CGFloat {
        let overlap = tabBarTop > 0 ? max(0, containerBottom - tabBarTop) : fallbackBarClearance
        return overlap + bottomMargin
    }

    /// The strip header currently shown (nil when the plain title shows).
    private var activeHeader: TabSheetHeader? {
        showsPushedHeader ? viewModel.pushedHeader : nil
    }

    /// Height of the header strip for the current destination.
    private var currentHeaderHeight: CGFloat {
        guard let pushed = activeHeader else { return headerHeight }
        if pushed.isInline { return inlineHeaderHeight }
        return pushed.hasDetailLine ? pushedDetailHeaderHeight : headerHeight
    }

    /// Tallest the sheet may be: a pushed place page's content height plus the strip and bottom clearance; nil when uncapped.
    private func heightCap(bottomInset: CGFloat) -> CGFloat? {
        guard activeHeader?.isInline == true, let content = viewModel.placeContentHeight else { return nil }
        return currentHeaderHeight + content + bottomInset
    }

    private func sheet(containerHeight: CGFloat, bottomInset: CGFloat) -> some View {
        let ceiling = min(heightCap(bottomInset: bottomInset) ?? containerHeight, containerHeight)
        let resting = min(viewModel.detent.height(in: containerHeight), ceiling)
        let height = min(max(resting - dragTranslation, minimumHeight), ceiling)
        return VStack(spacing: 0) {
            header(containerHeight: containerHeight, heightCap: heightCap(bottomInset: bottomInset))
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.bottom, bottomInset)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height, alignment: .top)
        .background(Color(.systemBackground))
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: cornerRadius, topTrailingRadius: cornerRadius, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 12, x: 0, y: -2)
        .offset(y: isPresented ? 0 : height + 40)
        .animation(.spring(response: 0.38, dampingFraction: 0.88), value: isPresented)
        .animation(.spring(response: 0.38, dampingFraction: 0.88), value: viewModel.detent)
        .animation(.easeOut(duration: 0.25), value: viewModel.placeContentHeight)
        .animation(.spring(response: 0.3, dampingFraction: 0.9), value: dragTranslation == 0)
        .allowsHitTesting(isPresented)
        .accessibilityHidden(!isPresented)
    }

    private func header(containerHeight: CGFloat, heightCap: CGFloat?) -> some View {
        let pushed = activeHeader
        return VStack(alignment: .leading, spacing: 0) {
            Capsule()
                .fill(Color(.systemGray3))
                .frame(width: 36, height: 5)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
            ZStack(alignment: .topLeading) {
                if let pushed, pushed.isInline {
                    Color.clear.frame(height: 0)
                } else if let pushed {
                    TabSheetHeaderContent(header: pushed)
                        .id(pushed.id)
                        .transition(.opacity.combined(with: .offset(x: 12)))
                } else {
                    Text(title)
                        .font(.title2.weight(.bold))
                        .padding(.horizontal, 16)
                        .accessibilityAddTraits(.isHeader)
                        .transition(.opacity)
                }
            }
            .padding(.top, 6)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            Spacer(minLength: 0)
        }
        .frame(height: currentHeaderHeight)
        .frame(maxWidth: .infinity, alignment: .leading)
        .clipped()
        .contentShape(Rectangle())
        .animation(.easeInOut(duration: 0.2), value: pushed?.id)
        .gesture(dragGesture(containerHeight: containerHeight, heightCap: heightCap))
    }

    private func dragGesture(containerHeight: CGFloat, heightCap: CGFloat?) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .updating($dragTranslation) { value, state, _ in
                state = value.translation.height
            }
            .onEnded { value in
                let shouldDismiss = viewModel.settle(
                    afterDragTranslation: value.translation.height,
                    predictedTranslation: value.predictedEndTranslation.height,
                    containerHeight: containerHeight,
                    heightCap: heightCap
                )
                if shouldDismiss { onDismiss() }
            }
    }
}

extension View {
    /// Keeps a tab's view alive inside the sheet but invisible and untouchable while another tab is showing.
    func tabLayer(isActive: Bool) -> some View {
        opacity(isActive ? 1 : 0)
            .allowsHitTesting(isActive)
            .accessibilityHidden(!isActive)
    }
}
