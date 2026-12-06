//
//  ImageLoadingUtilityTests.swift
//  locTests
//
//  Tests for photo URL ranking and Google CDN URL classification.
//

import XCTest
@testable import loc

final class ImageLoadingUtilityTests: XCTestCase {

    /// Permanent stored URLs should sort ahead of expiring Google photo links.
    func testRankedPhotoURLsPreferStoredOverGoogle() {
        let google = "https://lh3.googleusercontent.com/p/stale=s400"
        let stored = "https://xyz.supabase.co/storage/v1/object/public/places/photo.jpg"
        let ranked = ImageLoadingUtility.rankedPhotoURLs([google, stored, google])
        XCTAssertEqual(ranked, [stored, google])
    }

    /// Empty and legacy Firebase URLs are dropped.
    func testRankedPhotoURLsDropsEmptyAndFirebase() {
        let ranked = ImageLoadingUtility.rankedPhotoURLs([
            "",
            "https://firebasestorage.googleapis.com/v0/b/old/o/x",
            "https://example.com/ok.jpg"
        ])
        XCTAssertEqual(ranked, ["https://example.com/ok.jpg"])
    }

    /// Google Places API and CDN hosts are treated as transient.
    func testTransientGoogleURLDetection() {
        XCTAssertTrue(ImageLoadingUtility.isTransientGoogleURL("https://maps.googleapis.com/maps/api/place/photo?ref=abc"))
        XCTAssertTrue(ImageLoadingUtility.isTransientGoogleURL("https://lh3.googleusercontent.com/p/abc"))
        XCTAssertFalse(ImageLoadingUtility.isTransientGoogleURL("https://xyz.supabase.co/storage/v1/object/public/photo.jpg"))
    }

    /// Billed Places photo links (legacy and new API) are recognised and never ranked, so they are never loaded.
    func testBilledGooglePhotoURLsAreDroppedFromRanking() {
        let legacy = "https://maps.googleapis.com/maps/api/place/photo?maxwidth=1600&photo_reference=abc"
        let modern = "https://places.googleapis.com/v1/places/x/photos/y/media?maxWidthPx=800"
        let stored = "https://xyz.supabase.co/storage/v1/object/public/places/photo.jpg"
        XCTAssertTrue(ImageLoadingUtility.isBilledGooglePhotoURL(legacy))
        XCTAssertTrue(ImageLoadingUtility.isBilledGooglePhotoURL(modern))
        XCTAssertFalse(ImageLoadingUtility.isBilledGooglePhotoURL("https://lh3.googleusercontent.com/p/abc"))
        XCTAssertFalse(ImageLoadingUtility.isBilledGooglePhotoURL(stored))
        XCTAssertEqual(ImageLoadingUtility.rankedPhotoURLs([legacy, modern, stored]), [stored])
    }

    /// The cache refuses billed URLs without touching the network.
    func testImageCacheNeverFetchesBilledGooglePhoto() async {
        let url = URL(string: "https://maps.googleapis.com/maps/api/place/photo?maxwidth=400&photo_reference=abc")!
        let image = await ImageCacheService.shared.fetchImage(for: url, targetSize: CGSize(width: 100, height: 100))
        XCTAssertNil(image)
    }

    /// The shared-session guard fails billed requests immediately (AsyncImage path).
    func testSharedSessionBlocksBilledGooglePhoto() async {
        ImageNetworkSetup.install()
        let url = URL(string: "https://maps.googleapis.com/maps/api/place/photo?maxwidth=400&photo_reference=abc")!
        do {
            _ = try await URLSession.shared.data(from: url)
            XCTFail("billed Google photo request should be blocked")
        } catch let error as URLError {
            XCTAssertEqual(error.code, .resourceUnavailable)
        } catch {
            XCTFail("unexpected error \(error)")
        }
    }
}
