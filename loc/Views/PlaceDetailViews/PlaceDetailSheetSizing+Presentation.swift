//
//  PlaceDetailSheetSizing+Presentation.swift
//  loc
//
//  Turns the pure detent sizing into SwiftUI presentation detents.
//

import SwiftUI

extension PlaceDetailSheetSizing {
    /// The peek detent, plus the large detent when it is meaningfully taller.
    var presentationDetents: Set<PresentationDetent> {
        var detents: Set<PresentationDetent> = [.height(peek)]
        if let large { detents.insert(.height(large)) }
        return detents
    }
}
