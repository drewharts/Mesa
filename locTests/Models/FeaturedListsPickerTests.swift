import CoreLocation
import XCTest
@testable import loc

final class FeaturedListsPickerTests: XCTestCase {

    func testFallbackWithoutLocationIsNYC() {
        let hero = FeaturedLists.hero(near: nil)
        XCTAssertEqual(hero.listId, FeaturedLists.fallbackListId)
        XCTAssertEqual(hero.cityName, "NYC")
        XCTAssertEqual(FeaturedLists.otherCities(near: nil).count, FeaturedLists.all.count - 1)
        XCTAssertFalse(FeaturedLists.otherCities(near: nil).contains { $0.listId == hero.listId })
    }

    func testTimesSquareSelectsNYC() {
        assertHero(at: 40.758, -73.985, city: "NYC")
    }

    func testBerkeleySelectsSanFrancisco() {
        assertHero(at: 37.8715, -122.2730, city: "San Francisco")
    }

    func testSantaMonicaSelectsLosAngeles() {
        assertHero(at: 34.0195, -118.4912, city: "Los Angeles")
    }

    func testWinnetkaSelectsChicago() {
        assertHero(at: 42.1083, -87.7359, city: "Chicago")
    }

    func testMiamiBeachSelectsMiami() {
        assertHero(at: 25.7907, -80.1300, city: "Miami")
    }

    func testArlingtonSelectsWashingtonDC() {
        assertHero(at: 38.8816, -77.0910, city: "Washington DC")
    }

    func testSomervilleSelectsBoston() {
        assertHero(at: 42.3876, -71.0995, city: "Boston")
    }

    func testTheStripSelectsLasVegas() {
        assertHero(at: 36.1147, -115.1728, city: "Las Vegas")
    }

    func testFrenchQuarterSelectsNewOrleans() {
        assertHero(at: 29.9584, -90.0644, city: "New Orleans")
    }

    func testDowntownAustinSelectsAustin() {
        let hero = assertHero(at: 30.2672, -97.7431, city: "Austin")
        XCTAssertFalse(hero.offersFindTable)
    }

    func testCapitolHillSeattleSelectsSeattle() {
        assertHero(at: 47.6166, -122.3180, city: "Seattle")
    }

    func testBaltimoreSelectsWashingtonDC() {
        assertHero(at: 39.2904, -76.6122, city: "Washington DC")
    }

    func testPhiladelphiaSelectsNYC() {
        assertHero(at: 39.9526, -75.1652, city: "NYC")
    }

    func testFarAwayFallsBackToNYC() {
        // London
        assertHero(at: 51.5074, -0.1278, city: "NYC")
        // Denver
        assertHero(at: 39.7392, -104.9903, city: "NYC")
        // Portland, OR is ~233 km from Seattle, outside the 200 km radius
        assertHero(at: 45.5152, -122.6784, city: "NYC")
        // Houston is ~235 km from Austin
        assertHero(at: 29.7604, -95.3698, city: "NYC")
    }

    func testOtherCitiesExcludeHeroAndPreferNearerCities() {
        let location = CLLocation(latitude: 37.8715, longitude: -122.2730) // Berkeley
        let hero = FeaturedLists.hero(near: location)
        let others = FeaturedLists.otherCities(near: location)
        XCTAssertEqual(hero.cityName, "San Francisco")
        XCTAssertEqual(others.count, FeaturedLists.all.count - 1)
        XCTAssertFalse(others.contains { $0.listId == hero.listId })
        // Seattle is closer to Berkeley than Miami is.
        let seattle = others.firstIndex { $0.cityName == "Seattle" }!
        let miami = others.firstIndex { $0.cityName == "Miami" }!
        XCTAssertLessThan(seattle, miami)
    }

    func testAllListIdsAreUniqueAndLowercased() {
        let ids = FeaturedLists.all.map(\.listId)
        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertTrue(ids.allSatisfy { $0 == $0.lowercased() })
        XCTAssertTrue(FeaturedLists.all.contains { $0.listId == FeaturedLists.fallbackListId })
        XCTAssertTrue(FeaturedLists.all.first { $0.cityName == "Austin" }?.offersFindTable == false)
        XCTAssertTrue(FeaturedLists.all.filter { $0.cityName != "Austin" }.allSatisfy(\.offersFindTable))
    }

    @discardableResult
    private func assertHero(at latitude: Double, _ longitude: Double, city: String, file: StaticString = #filePath, line: UInt = #line) -> FeaturedListConfig {
        let location = CLLocation(latitude: latitude, longitude: longitude)
        let hero = FeaturedLists.hero(near: location)
        XCTAssertEqual(hero.cityName, city, file: file, line: line)
        let others = FeaturedLists.otherCities(near: location)
        XCTAssertFalse(others.contains { $0.listId == hero.listId }, file: file, line: line)
        XCTAssertEqual(others.count, FeaturedLists.all.count - 1, file: file, line: line)
        return hero
    }
}
