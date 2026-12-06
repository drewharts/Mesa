//
//  PlaceSheetDetentController.swift
//  loc
//
//  Lets the place detail sheet's fixed title header change the system sheet
//  detent. Native sheet drags on that header are unreliable when background
//  map interaction is enabled, so the header reports a finished drag and
//  the presenter sets the detent. Nil outside the map-tab system sheet.
//

import SwiftUI

struct PlaceSheetDetentController {
    let set: (PlaceDetailSheetDetent) -> Void
}

private struct PlaceSheetDetentControllerKey: EnvironmentKey {
    static let defaultValue: PlaceSheetDetentController? = nil
}

extension EnvironmentValues {
    var placeSheetDetentController: PlaceSheetDetentController? {
        get { self[PlaceSheetDetentControllerKey.self] }
        set { self[PlaceSheetDetentControllerKey.self] = newValue }
    }
}

/// Dragging the title row up opens the large detent; dragging it down returns to the pin peek.
struct PlaceSheetHeaderDragModifier: ViewModifier {
    let controller: PlaceSheetDetentController?

    func body(content: Content) -> some View {
        if let controller {
            content.highPriorityGesture(
                DragGesture(minimumDistance: 16, coordinateSpace: .global)
                    .onEnded { value in
                        if value.translation.height < -40 {
                            controller.set(.large)
                        } else if value.translation.height > 40 {
                            controller.set(.pin)
                        }
                    }
            )
        } else {
            content
        }
    }
}
