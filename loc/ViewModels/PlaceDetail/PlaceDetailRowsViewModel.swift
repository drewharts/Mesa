//
//  PlaceDetailRowsViewModel.swift
//  loc
//
//  UI state for the compact info rows on place detail: the inline weekly hours expansion and the
//  static map snapshot.
//

import CoreLocation
import Foundation

@MainActor
final class PlaceDetailRowsViewModel: ObservableObject {
    @Published private(set) var isHoursExpanded: Bool = false

    /// Owns the map snapshot image for the map row.
    let mapSnapshot = PlaceMapSnapshotViewModel()

    /// Expands or collapses the weekly hours list.
    func toggleHours() {
        isHoursExpanded.toggle()
    }

    /// Returns the week's hours (today flagged) for the expanded hours row; empty when there are none.
    func weekHours(for openHours: [String]?) -> [DayHours] {
        guard isHoursExpanded, let openHours, !openHours.isEmpty else { return [] }
        return HoursFormatter.formatHours(openHours)
    }

    /// Collapses the hours and loads the map snapshot when the page shows a (new) place.
    func load(for place: DetailPlace?) async {
        isHoursExpanded = false
        await mapSnapshot.load(placeId: place?.id.uuidString ?? "", coordinate: place?.coordinate)
    }
}
