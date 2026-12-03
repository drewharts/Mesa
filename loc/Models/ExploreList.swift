//
//  ExploreList.swift
//  loc
//
//  Public list and city models for the Explore tab. Built client-side from existing
//  `place_lists` rows; there is no server-side popularity metric.
//

import Foundation
import CoreLocation

/// A public list surfaced on the Explore tab.
struct ExploreList: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let city: String?
    let imageURL: String?
    let ownerId: String
    let placeCount: Int
    let createdAt: String?
    let updatedAt: String?
    let latitude: Double?
    let longitude: Double?
    var ownerName: String? = nil
    var ownerPhotoURL: String? = nil

    /// The list's average location, when it has one.
    var location: CLLocation? {
        guard let latitude, let longitude else { return nil }
        return CLLocation(latitude: latitude, longitude: longitude)
    }

    /// "12 places" / "1 place" caption.
    var placeCountLabel: String {
        "\(placeCount) place\(placeCount == 1 ? "" : "s")"
    }
}

/// A city aggregated from public lists, with how many lists cover it.
struct ExploreCity: Identifiable, Hashable, Codable {
    let key: String
    let name: String
    /// Every raw `city` spelling folded into this entry (used to query its lists).
    let rawNames: [String]
    let listCount: Int

    var id: String { key }

    /// "3 lists" / "1 list" caption.
    var listCountLabel: String {
        "\(listCount) list\(listCount == 1 ? "" : "s")"
    }
}

/// Owner display info attached to explore lists after a batched user lookup.
struct ExploreListOwner {
    let name: String
    let photoURL: String?
}

/// Sort options for a city's lists.
enum ExploreListSort: String, CaseIterable, Identifiable {
    case popular = "Popular"
    case newest = "Newest"
    case mostPlaces = "Most places"

    var id: String { rawValue }
}


extension ExploreList {
    /// Enough to open a featured list's sheet before its row has been fetched (title and id are known from the card).
    static func provisional(from config: FeaturedListConfig) -> ExploreList {
        ExploreList(
            id: config.listId,
            name: config.title,
            city: nil,
            imageURL: nil,
            ownerId: "",
            placeCount: 0,
            createdAt: nil,
            updatedAt: nil,
            latitude: nil,
            longitude: nil
        )
    }

    /// A profile list opened in the Explore sheet so its places can be pinned on the map.
    init(_ list: LightweightPlaceList, ownerId: String, ownerName: String?, ownerPhotoURL: String?) {
        self.init(
            id: list.list_id,
            name: list.name,
            city: list.city,
            imageURL: list.image,
            ownerId: list.owner_id ?? ownerId,
            placeCount: list.place_count,
            createdAt: list.created_at,
            updatedAt: list.updated_at,
            latitude: list.averageLocation?.latitude,
            longitude: list.averageLocation?.longitude,
            ownerName: list.owner_name ?? ownerName,
            ownerPhotoURL: list.owner_photo_url ?? ownerPhotoURL
        )
    }
}
