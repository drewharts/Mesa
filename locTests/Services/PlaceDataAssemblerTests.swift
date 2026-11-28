//
//  PlaceDataAssemblerTests.swift
//  locTests
//
//  Tests for assembling a DetailPlace from backend DTOs and merging photo URLs.
//

import XCTest
@testable import loc

final class PlaceDataAssemblerTests: XCTestCase {

    /// Decodes a BackendPlaceDTO from a JSON dictionary.
    private func decodeDTO(_ dict: [String: Any]) throws -> BackendPlaceDTO {
        let data = try JSONSerialization.data(withJSONObject: dict)
        return try JSONDecoder().decode(BackendPlaceDTO.self, from: data)
    }

    /// Minimal backend place JSON used by assembler tests.
    private func minimalDTOJSON(id: String = UUID().uuidString, name: String = "La Tete d'Or") -> [String: Any] {
        return [
            "id": id,
            "name": name
        ]
    }

    /// Backend photoUrls and thumbnailUrl are combined, with stored URLs ranked first.
    func testAssembleFromDTOUsesPhotoUrlsNotJustThumbnail() throws {
        var json = minimalDTOJSON()
        json["thumbnailUrl"] = "https://lh3.googleusercontent.com/p/stale=s400"
        json["photoUrls"] = [
            "https://example.supabase.co/storage/v1/object/public/places/1.jpg",
            "https://lh3.googleusercontent.com/p/other"
        ]

        let dto = try decodeDTO(json)
        let place = dto.toDetailPlace()

        XCTAssertNotNil(place)
        XCTAssertEqual(place?.photoUrls?.first?.contains("supabase.co"), true)
        XCTAssertEqual(place?.photoUrls?.count, 3)
    }

    /// Merge keeps stored photos when the overlay only has a thumbnail.
    func testMergeKeepsRicherPhotoSetFromBase() {
        var base = DetailPlace()
        base.photoUrls = ["https://example.supabase.co/storage/v1/object/public/places/1.jpg"]
        var overlay = DetailPlace()
        overlay.name = "Updated"
        overlay.photoUrls = ["https://lh3.googleusercontent.com/p/stale"]

        let merged = PlaceDataAssembler.merge(base: base, overlay: overlay)
        XCTAssertEqual(merged.name, "Updated")
        XCTAssertEqual(merged.photoUrls?.first?.contains("supabase.co"), true)
        XCTAssertEqual(merged.photoUrls?.count, 2)
    }

    /// A thin overlay (nil or blank contact fields) must not erase the base's phone/website (Guesthouse bug).
    func testMergeKeepsBaseContactFieldsWhenOverlayIsBlank() {
        var base = DetailPlace()
        base.phone = "+1 212-555-0100"
        base.websiteUrl = "https://example.com"
        base.menuUrl = "https://example.com/menu"
        var overlay = DetailPlace()
        overlay.phone = nil
        overlay.websiteUrl = "  "

        let merged = PlaceDataAssembler.merge(base: base, overlay: overlay)
        XCTAssertEqual(merged.phone, "+1 212-555-0100")
        XCTAssertEqual(merged.websiteUrl, "https://example.com")
        XCTAssertEqual(merged.menuUrl, "https://example.com/menu")
    }

    /// Non-blank overlay contact fields still win over the base.
    func testMergeOverlayContactFieldsWinWhenPresent() {
        var base = DetailPlace()
        base.websiteUrl = "https://old.example.com"
        var overlay = DetailPlace()
        overlay.websiteUrl = "https://new.example.com"

        XCTAssertEqual(PlaceDataAssembler.merge(base: base, overlay: overlay).websiteUrl, "https://new.example.com")
    }
}
