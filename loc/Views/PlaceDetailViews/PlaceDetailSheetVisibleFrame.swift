//
//  PlaceDetailSheetVisibleFrame.swift
//  loc
//
//  The map-tab place sheet is presented in a full-screen container and only
//  the bottom fraction is visible. Content that fills the container therefore
//  lays out its title above the peek. This modifier sizes the page to the
//  visible sheet chrome and pins it to the bottom of that container.
//

import SwiftUI
import UIKit

struct PlaceDetailSheetVisibleFrame: ViewModifier {
    @State private var visible: CGSize = .zero

    func body(content: Content) -> some View {
        GeometryReader { geo in
            let size = resolvedSize(in: geo)
            content
                .frame(width: size.width, height: size.height, alignment: .top)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .background {
                    SheetChromeSizeReader { newSize in
                        if abs(newSize.width - visible.width) > 0.5
                            || abs(newSize.height - visible.height) > 0.5 {
                            visible = newSize
                        }
                    }
                }
        }
        .ignoresSafeArea()
    }

    private func resolvedSize(in geo: GeometryProxy) -> CGSize {
        if visible.height > 0 {
            return visible
        }
        return CGSize(
            width: geo.size.width,
            height: geo.size.height * SheetHeights.placeFromPinFraction
        )
    }
}

private struct SheetChromeSizeReader: UIViewRepresentable {
    var onChange: (CGSize) -> Void

    func makeUIView(context: Context) -> ChromeView {
        let view = ChromeView()
        view.onChange = onChange
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ uiView: ChromeView, context: Context) {
        uiView.onChange = onChange
        uiView.report()
    }

    final class ChromeView: UIView {
        var onChange: ((CGSize) -> Void)?

        override func layoutSubviews() {
            super.layoutSubviews()
            report()
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            report()
        }

        func report() {
            guard let size = Self.chromeSize(from: self) else { return }
            let callback = onChange
            DispatchQueue.main.async {
                callback?(size)
            }
        }

        static func chromeSize(from view: UIView) -> CGSize? {
            guard let window = view.window else { return nil }
            var current: UIView? = view
            var fallback: UIView?
            while let cursor = current {
                let name = String(describing: type(of: cursor))
                if name.contains("DropShadow") || name.contains("SheetContent") {
                    return cursor.bounds.size
                }
                let frameInWindow = cursor.convert(cursor.bounds, to: window)
                if cursor.bounds.height < window.bounds.height - 20,
                   frameInWindow.maxY >= window.bounds.maxY - 2,
                   cursor.bounds.width >= window.bounds.width * 0.8 {
                    fallback = cursor
                }
                current = cursor.superview
            }
            return fallback?.bounds.size
        }
    }
}

extension View {
    func placeDetailSheetVisibleFrame() -> some View {
        modifier(PlaceDetailSheetVisibleFrame())
    }
}
