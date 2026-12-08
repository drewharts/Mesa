//
//  TabSheetDragController.swift
//  loc
//
//  Lets a destination's own fixed header (for example the place title row) drive the
//  custom tab sheet's height the same way the grabber strip does. Nil inside a system
//  sheet, where a non-scrolling header already resizes the detent natively.
//

import SwiftUI

struct TabSheetDragController {
    let update: (CGFloat) -> Void
    let end: (_ translation: CGFloat, _ predicted: CGFloat) -> Void
}

private struct TabSheetDragControllerKey: EnvironmentKey {
    static let defaultValue: TabSheetDragController? = nil
}

extension EnvironmentValues {
    var tabSheetDragController: TabSheetDragController? {
        get { self[TabSheetDragControllerKey.self] }
        set { self[TabSheetDragControllerKey.self] = newValue }
    }
}

/// Attaches the custom tab-sheet drag only when a controller is in the environment.
struct TabSheetHeaderDragModifier: ViewModifier {
    let controller: TabSheetDragController?

    func body(content: Content) -> some View {
        if let controller {
            content.simultaneousGesture(
                DragGesture(minimumDistance: 8, coordinateSpace: .global)
                    .onChanged { controller.update($0.translation.height) }
                    .onEnded { value in
                        controller.end(value.translation.height, value.predictedEndTranslation.height)
                    }
            )
        } else {
            content
        }
    }
}
