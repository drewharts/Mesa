//
//  ImageNetworkSetup.swift
//  loc
//
//  Single Responsibility: process-wide image networking defaults.
//  - Refuses Google's billed Place Photo endpoint on URLSession.shared (what AsyncImage uses), so a stale URL in
//    old data can never cost a Google request. Mesa serves stored copies of place photos instead.
//  - Gives URLSession.shared a real disk cache so AsyncImage does not re-download stored photos.
//

import Foundation

/// Fails any request to Google's billed Place Photo endpoints immediately.
final class BilledGooglePhotoBlocker: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool {
        guard let url = request.url?.absoluteString else { return false }
        return ImageLoadingUtility.isBilledGooglePhotoURL(url)
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        client?.urlProtocol(self, didFailWithError: URLError(.resourceUnavailable))
    }

    override func stopLoading() {}
}

enum ImageNetworkSetup {
    static func install() {
        URLProtocol.registerClass(BilledGooglePhotoBlocker.self)
        URLCache.shared = URLCache(memoryCapacity: 32 * 1024 * 1024, diskCapacity: 300 * 1024 * 1024, directory: nil)
    }
}
