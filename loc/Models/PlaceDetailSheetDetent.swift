//
//  PlaceDetailSheetDetent.swift
//  loc
//
//  The resting heights of the map-tab place detail sheet (pin peek / large),
//  mapped to SwiftUI presentation detents. Pure value type.
//
//  A pin tap must open at `.pin` and stay there while content loads. The sheet
//  used to advertise `.height(250)` and `.height(800)` with `.resizes`, so the
//  loading skeleton presented at ~0.29 and then jumped to the 800 pt max (~0.92)
//  as real content arrived.
//

import SwiftUI

enum PlaceDetailSheetDetent: String, CaseIterable {
    case pin
    case large

    /// Detent used when the place detail sheet opens from a map pin or search.
    static let `default`: PlaceDetailSheetDetent = .pin

    var presentationDetent: PresentationDetent {
        switch self {
        case .pin: return .fraction(SheetHeights.placeFromPinFraction)
        case .large: return .large
        }
    }

    /// Fraction of the screen the sheet covers at this detent.
    var screenFraction: CGFloat {
        switch self {
        case .pin: return SheetHeights.placeFromPinFraction
        case .large: return 1
        }
    }

    /// Scrolling the sheet's content must not change its height.
    static var contentInteraction: PresentationContentInteraction { .scrolls }

    /// Maps a SwiftUI detent back to one of the two heights.
    init?(_ detent: PresentationDetent) {
        if detent == PlaceDetailSheetDetent.pin.presentationDetent {
            self = .pin
        } else if detent == PlaceDetailSheetDetent.large.presentationDetent {
            self = .large
        } else {
            return nil
        }
    }

    static var allPresentationDetents: Set<PresentationDetent> {
        Set(allCases.map(\.presentationDetent))
    }

    /// The detent after content finishes loading. Loading is not a reason to move the sheet.
    static func detentAfterContentLoad(current: PlaceDetailSheetDetent) -> PlaceDetailSheetDetent {
        current
    }
}
