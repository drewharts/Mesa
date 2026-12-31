import XCTest
import CoreLocation
@testable import loc

@MainActor
final class TravelTimeViewModelTests: XCTestCase {
    /// A place without coordinates cannot calculate a travel time.
    func testPlaceWithoutCoordinatesIsNotCalculating() {
        let viewModel = TravelTimeViewModel()
        var place = DetailPlace()
        place.name = "Place without coordinates"
        viewModel.setPlace(place)
        XCTAssertEqual(viewModel.travelTime, "N/A")
    }

    /// A place with coordinates waits until the user's location is available.
    func testPlaceWithCoordinatesWaitsForLocation() {
        let viewModel = TravelTimeViewModel()
        var place = DetailPlace()
        place.name = "Wenwen"
        place.coordinate = CLLocationCoordinate2D(latitude: 40.7295, longitude: -73.9545)
        viewModel.setPlace(place)
        XCTAssertEqual(viewModel.travelTime, "Calculating...")
    }
}
