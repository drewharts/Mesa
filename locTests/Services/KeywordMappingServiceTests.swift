//
//  KeywordMappingServiceTests.swift
//  locTests
//

import XCTest
@testable import loc

final class KeywordMappingServiceTests: XCTestCase {

    /// Complete keywords take priority over longer keywords and unrelated substrings.
    @MainActor
    func testKeywordSuggestionsMatchWholeWordsAndPrefixes() {
        let service = KeywordMappingService.shared

        XCTAssertEqual(service.findMatchingKeywords(in: "bar").first?.keyword, "bar")
        XCTAssertEqual(service.findMatchingKeywords(in: "bar").first?.types, ["wine_bar", "cocktail_bar", "irish_pub"])
        XCTAssertEqual(service.findMatchingKeywords(in: "tea").map { $0.keyword }, ["tea"])
        XCTAssertEqual(service.findMatchingKeywords(in: "tea").first?.types, ["tea_house"])
        XCTAssertEqual(service.findMatchingKeywords(in: "burger").map { $0.keyword }, ["burger"])
        XCTAssertEqual(service.findMatchingKeywords(in: "burger").first?.types, ["hamburger_restaurant", "american_restaurant"])
        XCTAssertTrue(service.findMatchingKeywords(in: "Barbuto").isEmpty)

        XCTAssertEqual(service.findMatchingKeywords(in: "pizz").first?.keyword, "pizza")
        XCTAssertEqual(service.findMatchingKeywords(in: "ice cre").first?.keyword, "ice cream")
        XCTAssertEqual(service.findMatchingKeywords(in: "  BEST BURGERS in Brooklyn! ").first?.keyword, "burger")
        XCTAssertEqual(service.findMatchingKeywords(in: "steak").map { $0.keyword }, ["steak"])
        XCTAssertEqual(service.findMatchingKeywords(in: "hamburger").map { $0.keyword }, ["hamburger"])
        XCTAssertEqual(service.findMatchingKeywords(in: "best bar in Brooklyn").first?.keyword, "bar")
        XCTAssertTrue(service.findMatchingKeywords(in: "").isEmpty)
        XCTAssertTrue(service.findMatchingKeywords(in: "  ! ").isEmpty)
    }
}
