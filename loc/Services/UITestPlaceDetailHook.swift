//
//  UITestPlaceDetailHook.swift
//  loc
//
//  DEBUG-only helper so CI can present the map-tab place detail sheet on demand
//  (same path as a pin tap: selectPlace + isDetailSheetPresented) and screenshot it.
//

import Foundation

enum UITestPlaceDetailHook {
    /// True when a UI test asked to drive the map-tab place detail sheet.
    static var isRequested: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["UITEST_PRESENT_PLACE_DETAIL"] == "1"
        #else
        false
        #endif
    }

    /// Presents a fixture place on the map-tab detail sheet. No-op in Release.
    @MainActor
    static func presentFixture(selectedPlaceVM: SelectedPlaceViewModel) {
        #if DEBUG
        var place = DetailPlace()
        if ProcessInfo.processInfo.environment["UITEST_BEFORE_SANTI"] == "1" {
            place.id = UUID(uuidString: "4FF2D4C2-D422-4321-BC1E-20FDD34F272D")!
            place.name = "Santi"
            place.address = "11 E 53rd St, New York, NY 10022, USA"
            place.city = "New York"
            place.categories = ["restaurant"]
            selectedPlaceVM.selectPlaceAndFetchDetails(place, shouldAnimateMap: false)
            selectedPlaceVM.isDetailSheetPresented = true
            return
        }
        place.name = "Wenwen"
        place.description = "This relaxed Greenpoint spot offers a lively yet conversational Taiwanese dinner setting."
        place.rating = 4.5
        place.userRatingsTotal = 809
        place.categories = ["Restaurant"]
        place.websiteUrl = "https://example.com"
        place.phone = "555-0100"
        selectedPlaceVM.selectPlace(place, shouldAnimateMap: false)
        selectedPlaceVM.isDetailSheetPresented = true
        #endif
    }

    /// Selects a different fixture place without dismissing the sheet (same path as tapping a second pin).
    @MainActor
    static func presentSecondFixture(selectedPlaceVM: SelectedPlaceViewModel) {
        #if DEBUG
        var place = DetailPlace()
        place.name = "Lilia"
        place.description = "A pasta-focused restaurant in Williamsburg."
        place.rating = 4.6
        place.userRatingsTotal = 1200
        place.categories = ["Restaurant"]
        place.websiteUrl = "https://example.com/lilia"
        place.phone = "555-0101"
        selectedPlaceVM.selectPlace(place, shouldAnimateMap: false)
        selectedPlaceVM.isDetailSheetPresented = true
        #endif
    }
}
