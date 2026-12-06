//
//  ImageLoadingUtility.swift
//  loc
//
//  Shared image loading utilities used by photo ViewModels.
//

import Foundation
import UIKit

enum ImageLoadingUtility {
    /// Google's Place Photo endpoints bill a request on every load (and their URLs embed an API key).
    /// Mesa serves stored copies instead; the app never loads these.
    static func isBilledGooglePhotoURL(_ url: String) -> Bool {
        url.contains("maps.googleapis.com/maps/api/place/photo")
            || (url.contains("places.googleapis.com") && url.contains("/media"))
    }

    /// Stored / permanent URLs first; Google CDN links last since they often expire. Billed Places photo links are dropped.
    static func rankedPhotoURLs(_ urls: [String]) -> [String] {
        var seen = Set<String>()
        let clean = urls.filter {
            !$0.isEmpty && !$0.contains("firebasestorage.googleapis.com") && !isBilledGooglePhotoURL($0) && seen.insert($0).inserted
        }
        return clean.filter { !isTransientGoogleURL($0) } + clean.filter { isTransientGoogleURL($0) }
    }

    /// Returns true for Google photo links that commonly expire or require a live API key.
    static func isTransientGoogleURL(_ url: String) -> Bool {
        url.contains("googleapis.com") || url.contains("googleusercontent.com") || url.contains("gstatic.com")
    }

    /// Transforms a Google CDN URL to request higher resolution.
    static func getHighResGoogleURL(_ imageUrl: String, maxSize: Int = 1600) -> String {
        guard imageUrl.contains("lh3.googleusercontent.com") else {
            return imageUrl
        }

        var baseUrl = imageUrl
        if let range = baseUrl.range(of: "=s\\d+.*$", options: .regularExpression) {
            baseUrl.removeSubrange(range)
        }
        if let range = baseUrl.range(of: "=w\\d+-h\\d+.*$", options: .regularExpression) {
            baseUrl.removeSubrange(range)
        }

        return "\(baseUrl)=s\(maxSize)"
    }

    /// Loads an image from a URL, blocking legacy Firebase URLs and upgrading Google CDN resolution.
    static func loadImageFromURL(imageUrl: String) async -> UIImage? {
        if imageUrl.contains("firebasestorage.googleapis.com") || isBilledGooglePhotoURL(imageUrl) {
            return nil
        }

        let highResUrl = getHighResGoogleURL(imageUrl, maxSize: 1600)

        guard let url = URL(string: highResUrl) else { return nil }

        do {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 5.0
            config.timeoutIntervalForResource = 10.0
            let session = URLSession(configuration: config)

            let (data, response) = try await session.data(from: url)
            if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode != 200 {
                return nil
            }
            // Downsample off the main thread (this static async func is nonisolated);
            // 1600px covers a full-width 4:5 card on 3x screens.
            return ImageCacheService.decodeDownsampled(data: data, maxPixelSize: 1600)
        } catch {
            return nil
        }
    }
}
