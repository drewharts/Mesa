import XCTest
@testable import loc

final class PlaceDetailInfoRowsTests: XCTestCase {
    func testHoursSummaryCombinesStatusAndChangeText() {
        XCTAssertEqual(PlaceDetailInfoRows.hoursSummary(status: .open, changeText: "Closes 11 PM"), "Open · Closes 11 PM")
        XCTAssertEqual(PlaceDetailInfoRows.hoursSummary(status: .closed, changeText: "Opens 9 AM"), "Closed · Opens 9 AM")
        XCTAssertEqual(PlaceDetailInfoRows.hoursSummary(status: .open, changeText: nil), "Open")
        XCTAssertEqual(PlaceDetailInfoRows.hoursSummary(status: .open, changeText: ""), "Open")
    }

    func testAlwaysOpenIgnoresChangeText() {
        XCTAssertEqual(PlaceDetailInfoRows.hoursSummary(status: .alwaysOpen, changeText: "Closes 11 PM"), "Open 24/7")
    }

    func testUnknownStatusWithHoursStillShowsExpandableRow() {
        let row = PlaceDetailInfoRows.hoursRow(openHours: ["2:11:0-2:22:0"], status: .unknown, changeText: nil)
        XCTAssertEqual(row?.summary, "Hours")
        XCTAssertEqual(row?.canExpand, true)
        XCTAssertEqual(row?.tone, .neutral)
    }

    func testNoStatusAndNoHoursHidesRow() {
        XCTAssertNil(PlaceDetailInfoRows.hoursRow(openHours: nil, status: .unknown, changeText: nil))
        XCTAssertNil(PlaceDetailInfoRows.hoursRow(openHours: [], status: .unknown, changeText: nil))
    }

    func testStatusWithoutHoursShowsNonExpandableRow() {
        let row = PlaceDetailInfoRows.hoursRow(openHours: nil, status: .open, changeText: "Closes 9 PM")
        XCTAssertEqual(row?.canExpand, false)
        XCTAssertEqual(row?.tone, .open)
    }

    func testToneByStatus() {
        XCTAssertEqual(PlaceDetailInfoRows.tone(for: .closingSoon(minutesRemaining: 10)), .caution)
        XCTAssertEqual(PlaceDetailInfoRows.tone(for: .closed), .closed)
        XCTAssertEqual(PlaceDetailInfoRows.tone(for: .permanentlyClosed), .neutral)
    }

    func testPriceNormalization() {
        XCTAssertEqual(PlaceDetailInfoRows.dollarSigns(from: "$$"), "$$")
        XCTAssertEqual(PlaceDetailInfoRows.dollarSigns(from: "3"), "$$$")
        XCTAssertEqual(PlaceDetailInfoRows.dollarSigns(from: "PRICE_LEVEL_MODERATE"), "$$")
        XCTAssertNil(PlaceDetailInfoRows.dollarSigns(from: ""))
        XCTAssertNil(PlaceDetailInfoRows.dollarSigns(from: "0"))
        XCTAssertNil(PlaceDetailInfoRows.dollarSigns(from: "unknown"))
        XCTAssertNil(PlaceDetailInfoRows.dollarSigns(from: nil))
    }

    func testPriceLineAddsCategoryOnlyWithPrice() {
        XCTAssertEqual(PlaceDetailInfoRows.priceLine(priceLevel: "$$", category: "Italian"), "$$ · Italian")
        XCTAssertEqual(PlaceDetailInfoRows.priceLine(priceLevel: "$$", category: " "), "$$")
        XCTAssertNil(PlaceDetailInfoRows.priceLine(priceLevel: nil, category: "Italian"))
    }

    func testMakeCollapsesRowsWithoutData() {
        let rows = PlaceDetailInfoRows.make(place: DetailPlace(), status: .unknown, changeText: nil, category: nil)
        XCTAssertTrue(rows.isEmpty)
    }

    func testMakeFillsRowsFromPlace() {
        var place = DetailPlace()
        place.address = " 10 Main St "
        place.priceLevel = "$$$"
        place.openHours = ["2:11:0-2:22:0"]
        let rows = PlaceDetailInfoRows.make(place: place, status: .open, changeText: "Closes 10 PM", category: "Bar")
        XCTAssertEqual(rows.address, "10 Main St")
        XCTAssertEqual(rows.price, "$$$ · Bar")
        XCTAssertEqual(rows.hours?.summary, "Open · Closes 10 PM")
    }
}
