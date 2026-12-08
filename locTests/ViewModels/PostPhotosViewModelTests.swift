//
//  PostPhotosViewModelTests.swift
//  locTests
//
//  Regression: a review photo that fails to load must not look like a successful empty
//  load (which hid the retry UI and left a grey shimmer on the place sheet).
//

import XCTest
@testable import loc

@MainActor
final class PostPhotosViewModelTests: XCTestCase {

    /// A billed Google Places photo URL is rejected immediately by ImageLoadingUtility,
    /// so this exercises the failure path without a network.
    private let rejectedURL = "https://maps.googleapis.com/maps/api/place/photo?maxwidth=400&photo_reference=abc"

    func testEmptyImagesAreLoadedWithNoPhotos() {
        let vm = PostPhotosViewModel()
        let post = makePost(id: "empty", images: [])
        vm.loadPostPhotos(for: post)
        XCTAssertEqual(vm.photoLoadingState(forPostId: post.id), .loaded)
        XCTAssertTrue(vm.photos(forPostId: post.id).isEmpty)
    }

    func testRejectedImageSetsErrorInsteadOfLoadedEmpty() async {
        let vm = PostPhotosViewModel()
        let post = makePost(id: "rejected", images: [rejectedURL])
        vm.loadPostPhotos(for: post)

        let finished = await waitForState(vm, postId: post.id) { $0 != .loading }
        XCTAssertTrue(finished, "photo load should finish")
        XCTAssertEqual(vm.photoLoadingState(forPostId: post.id), .error(NSError(domain: "PostPhotos", code: -1)))
        XCTAssertTrue(vm.photos(forPostId: post.id).isEmpty)
    }

    func testAlreadyErroredLoadIsNotRestartedUntilReload() async {
        let vm = PostPhotosViewModel()
        let post = makePost(id: "stuck", images: [rejectedURL])
        vm.loadPostPhotos(for: post)
        _ = await waitForState(vm, postId: post.id) { $0 != .loading }

        vm.loadPostPhotos(for: post)
        XCTAssertEqual(vm.photoLoadingState(forPostId: post.id), .error(NSError(domain: "PostPhotos", code: -1)))

        vm.reloadPostPhotos(for: post)
        XCTAssertEqual(vm.photoLoadingState(forPostId: post.id), .loading)
        _ = await waitForState(vm, postId: post.id) { $0 != .loading }
        XCTAssertEqual(vm.photoLoadingState(forPostId: post.id), .error(NSError(domain: "PostPhotos", code: -1)))
    }

    // MARK: - Helpers

    private func makePost(id: String, images: [String]) -> PlacePost {
        PlacePost(
            id: id,
            userId: "user",
            profilePhotoUrl: "",
            userFirstName: "Drew",
            userLastName: "Hartsfield",
            placeId: "place",
            placeName: "Ayat",
            text: "",
            timestamp: Date(),
            images: images,
            likes: 0
        )
    }

    private func waitForState(
        _ vm: PostPhotosViewModel,
        postId: String,
        timeout: TimeInterval = 2,
        predicate: (PostPhotosViewModel.LoadingState) -> Bool
    ) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if predicate(vm.photoLoadingState(forPostId: postId)) { return true }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        return predicate(vm.photoLoadingState(forPostId: postId))
    }
}
