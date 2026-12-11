//
//  FeaturedListConfig.swift
//  loc
//
//  Data-driven featured lists for the top of Explore. Add an entry to `FeaturedLists.all` to feature
//  another public list. Explore shows one location-aware hero (nearest city within the metro
//  radius, otherwise NYC) plus a thin "Other cities" row — not a vertical stack of every city.
//

import CoreLocation
import Foundation

/// One featured list and the copy its hero card shows.
struct FeaturedListConfig: Identifiable, Hashable {
    /// Lowercased `place_lists.id`.
    let listId: String
    let title: String
    let subtitle: String
    /// Shows the "Find a table" button and starts the availability flow from it (lists whose places are on Resy).
    let offersFindTable: Bool
    /// Short city label used on the "Other cities" row.
    let cityName: String
    let latitude: Double
    let longitude: Double
    /// How close the user must be (meters) for this city to win the hero over the NYC fallback.
    let metroRadiusMeters: CLLocationDistance

    var id: String { listId }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var location: CLLocation {
        CLLocation(latitude: latitude, longitude: longitude)
    }

    /// Creates a config, normalizing the id so it matches ids returned by the database.
    init(
        listId: String,
        title: String,
        subtitle: String,
        offersFindTable: Bool,
        cityName: String,
        latitude: Double,
        longitude: Double,
        metroRadiusMeters: CLLocationDistance = FeaturedLists.defaultMetroRadiusMeters
    ) {
        self.listId = listId.lowercased()
        self.title = title
        self.subtitle = subtitle
        self.offersFindTable = offersFindTable
        self.cityName = cityName
        self.latitude = latitude
        self.longitude = longitude
        self.metroRadiusMeters = metroRadiusMeters
    }
}

enum FeaturedLists {
    /// Used when the user has no location, or is farther than every city's metro radius.
    static let fallbackListId = "389894c6-3ee7-49d1-8d10-86dcae238b7d"

    /// ~200 km: Berkeley→SF, Somerville→Boston, Winnetka→Chicago, Miami Beach→Miami, Baltimore→DC.
    /// Portland, OR and Houston fall outside Seattle/Austin and get the NYC fallback.
    static let defaultMetroRadiusMeters: CLLocationDistance = 200_000

    /// Featured lists. Display order is the "Other cities" order when the user has no location.
    static let all: [FeaturedListConfig] = [
        FeaturedListConfig(
            listId: "389894C6-3EE7-49D1-8D10-86DCAE238B7D",
            title: "Hardest Tables in NYC",
            subtitle: "Live availability at NYC's hardest reservations",
            offersFindTable: true,
            cityName: "NYC",
            latitude: 40.758,
            longitude: -73.985
        ),
        FeaturedListConfig(
            listId: "4DC054DC-67A0-51C7-9DFA-B00FE9337CE8",
            title: "Hardest Tables in San Francisco",
            subtitle: "Live availability at San Francisco's hardest reservations",
            offersFindTable: true,
            cityName: "San Francisco",
            latitude: 37.7749,
            longitude: -122.4194
        ),
        FeaturedListConfig(
            listId: "4D342FAA-4306-5919-927E-F4ACAE4147DA",
            title: "Hardest Tables in Los Angeles",
            subtitle: "Live availability at Los Angeles's hardest reservations",
            offersFindTable: true,
            cityName: "Los Angeles",
            latitude: 34.0522,
            longitude: -118.2437
        ),
        FeaturedListConfig(
            listId: "B79CB83F-3A03-58A4-8A75-7E6DE499B8C4",
            title: "Hardest Tables in Chicago",
            subtitle: "Live availability at Chicago's hardest reservations",
            offersFindTable: true,
            cityName: "Chicago",
            latitude: 41.8781,
            longitude: -87.6298
        ),
        FeaturedListConfig(
            listId: "4CF65457-79D8-58B5-BFF3-30B656E4FC60",
            title: "Hardest Tables in Miami",
            subtitle: "Live availability at Miami's hardest reservations",
            offersFindTable: true,
            cityName: "Miami",
            latitude: 25.7617,
            longitude: -80.1918
        ),
        FeaturedListConfig(
            listId: "6B53DF3B-779B-570F-AC86-2562F43E08BE",
            title: "Hardest Tables in Washington DC",
            subtitle: "Live availability at Washington DC's hardest reservations",
            offersFindTable: true,
            cityName: "Washington DC",
            latitude: 38.9072,
            longitude: -77.0369
        ),
        FeaturedListConfig(
            listId: "11BFC6BB-A78F-5076-85B4-C11358E100A6",
            title: "Hardest Tables in Boston",
            subtitle: "Live availability at Boston's hardest reservations",
            offersFindTable: true,
            cityName: "Boston",
            latitude: 42.3601,
            longitude: -71.0589
        ),
        FeaturedListConfig(
            listId: "87B4A278-69A5-547E-9A24-482C66B7F21A",
            title: "Hardest Tables in Las Vegas",
            subtitle: "Live availability at Las Vegas's hardest reservations",
            offersFindTable: true,
            cityName: "Las Vegas",
            latitude: 36.1699,
            longitude: -115.1398
        ),
        FeaturedListConfig(
            listId: "343E5B18-26CB-5AF9-8D74-D38606AFDF1B",
            title: "Hardest Tables in New Orleans",
            subtitle: "Live availability at New Orleans's hardest reservations",
            offersFindTable: true,
            cityName: "New Orleans",
            latitude: 29.9511,
            longitude: -90.0715
        ),
        FeaturedListConfig(
            listId: "C2E1205A-C129-5995-BDA9-099BB6240FDF",
            title: "Hardest Tables in Austin",
            subtitle: "The hardest reservations in Austin",
            offersFindTable: false,
            cityName: "Austin",
            latitude: 30.2672,
            longitude: -97.7431
        ),
        FeaturedListConfig(
            listId: "CF04CAE8-3301-589E-9E8B-C7A2FEBE27E5",
            title: "Hardest Tables in Seattle",
            subtitle: "Live availability at Seattle's hardest reservations",
            offersFindTable: true,
            cityName: "Seattle",
            latitude: 47.6062,
            longitude: -122.3321
        )
    ]

    /// The list shown as the Explore hero for `location`. No location, or outside every metro radius, falls back to NYC.
    static func hero(near location: CLLocation?) -> FeaturedListConfig {
        guard let location, let city = nearestCity(near: location) else { return fallback }
        return city
    }

    /// Featured lists other than the current hero, nearest first when a location is known.
    static func otherCities(near location: CLLocation?) -> [FeaturedListConfig] {
        let heroId = hero(near: location).listId
        let rest = all.filter { $0.listId != heroId }
        guard let location else { return rest }
        return rest.sorted { distance(location, $0) < distance(location, $1) }
    }

    static var fallback: FeaturedListConfig {
        all.first { $0.listId == fallbackListId }!
    }

    /// Nearest featured city within its own metro radius, or `nil` if none qualify (caller should use the NYC fallback).
    static func nearestCity(near location: CLLocation) -> FeaturedListConfig? {
        let scored = all.map { config in (config, distance(location, config)) }
        guard let nearest = scored.min(by: { $0.1 < $1.1 }) else { return nil }
        return nearest.1 <= nearest.0.metroRadiusMeters ? nearest.0 : nil
    }

    private static func distance(_ location: CLLocation, _ config: FeaturedListConfig) -> CLLocationDistance {
        location.distance(from: config.location)
    }
}


