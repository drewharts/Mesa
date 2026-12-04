import XCTest
@testable import loc

final class VideoThumbnailURLTests: XCTestCase {

    /// Empty or whitespace-only values, which place-detail videos often have today, are not loadable.
    func testEmptyAndWhitespaceAreNotUsable() {
        XCTAssertNil(VideoThumbnailURL.parse(nil))
        XCTAssertNil(VideoThumbnailURL.parse(""))
        XCTAssertNil(VideoThumbnailURL.parse("   "))
        XCTAssertEqual(VideoThumbnailURL.resolvedString(""), "")
    }

    /// Invalid strings and non-http schemes are rejected so CustomImageLoader is not given a doomed URL.
    func testInvalidAndNonHTTPAreRejected() {
        XCTAssertNil(VideoThumbnailURL.parse("not a url"))
        XCTAssertNil(VideoThumbnailURL.parse("file:///tmp/thumb.jpg"))
    }

    /// Stored Supabase and live http(s) thumbnail links parse.
    func testHTTPThumbnailsParse() {
        let stored = "https://xyz.supabase.co/storage/v1/object/public/external_place_thumbnails/a.jpg"
        XCTAssertEqual(VideoThumbnailURL.parse(stored)?.absoluteString, stored)
        XCTAssertNotNil(VideoThumbnailURL.parse("http://example.com/thumb.jpg"))
        XCTAssertEqual(VideoThumbnailURL.resolvedString("  \(stored)  "), stored)
    }

    /// PR #275 only blocks billed Place Photo endpoints. A Google CDN video-tile URL is not billed.
    func testGoogleCDNThumbnailIsNotABilledPlacePhoto() {
        let googleCDN = "https://lh3.googleusercontent.com/gps-cs-s/AHVAweoExample"
        XCTAssertFalse(ImageLoadingUtility.isBilledGooglePhotoURL(googleCDN))
        XCTAssertNotNil(VideoThumbnailURL.parse(googleCDN))
    }
}
