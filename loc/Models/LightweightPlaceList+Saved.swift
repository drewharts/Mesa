//
//  LightweightPlaceList+Saved.swift
//  loc
//
//  Builds the profile-list record for a list the user saved from another creator.
//

import Foundation

extension LightweightPlaceList {
    /// A saved-list record for an Explore list: same id (opens the live original), creator name and photo, `is_saved`.
    static func saved(from list: ExploreList) -> LightweightPlaceList {
        LightweightPlaceList(
            list_id: list.id,
            name: list.name,
            is_public: true,
            image: list.imageURL,
            created_at: list.createdAt,
            updated_at: list.updatedAt,
            distance_meters: nil,
            place_count: list.placeCount,
            city: list.city,
            average_location_raw: Self.wkt(latitude: list.latitude, longitude: list.longitude),
            owner_name: list.ownerName,
            owner_photo_url: list.ownerPhotoURL,
            is_saved: true,
            owner_id: list.ownerId
        )
    }

    /// User id a share link should carry: the creator for a saved list, else the given (current) user.
    func shareUserId(fallback: String) -> String {
        guard isSavedByMe, let owner_id, !owner_id.isEmpty else { return fallback }
        return owner_id
    }

    /// "POINT(lon lat)" for the list's average location, or nil when it has none.
    private static func wkt(latitude: Double?, longitude: Double?) -> String? {
        guard let latitude, let longitude else { return nil }
        return "POINT(\(longitude) \(latitude))"
    }
}
