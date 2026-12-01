import Foundation
import SwiftUI
import UIKit
import ImageIO
import os

/// Deduplicates concurrent image download requests for the same URL.
private actor ImageDownloadCoordinator {
    private var inFlightTasks: [URL: Task<UIImage?, Never>] = [:]

    /// Returns the image for the URL, reusing an in-flight download if one exists.
    func fetch(url: URL, download: @Sendable @escaping () async -> UIImage?) async -> UIImage? {
        if let existing = inFlightTasks[url] {
            return await existing.value
        }
        let task = Task { await download() }
        inFlightTasks[url] = task
        let result = await task.value
        inFlightTasks.removeValue(forKey: url)
        return result
    }
}

/// Counting gate that lets at most `limit` image downloads run at once; the rest wait in FIFO order.
private actor ImageLoadGate {
    private let limit: Int
    private var running = 0
    private var waiters: [CheckedContinuation<Void, Never>] = []

    init(limit: Int) { self.limit = limit }

    /// Waits for a free download slot.
    func acquire() async {
        if running < limit {
            running += 1
            return
        }
        await withCheckedContinuation { waiters.append($0) }
    }

    /// Frees a slot, handing it straight to the next waiter when there is one.
    func release() {
        if waiters.isEmpty {
            running -= 1
        } else {
            waiters.removeFirst().resume()
        }
    }
}

// Singleton class for managing image caching throughout the app
class ImageCacheService {
    static let shared = ImageCacheService()
    
    // Main cache for storing images
    private let imageCache = NSCache<NSString, UIImage>()
    
    // Secondary disk cache
    private let fileManager = FileManager.default
    private let cacheDirectory: URL
    
    private init() {
        // Set up cache configuration
        imageCache.countLimit = 300 // Max number of objects
        imageCache.totalCostLimit = 150 * 1024 * 1024 // ~150MB of decoded bitmap memory (cost = decoded bytes)
        
        // Create disk cache directory
        let cachesDirectory = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first!
        cacheDirectory = cachesDirectory.appendingPathComponent("ImageCache")
        
        // Create directory if it doesn't exist
        if !fileManager.fileExists(atPath: cacheDirectory.path) {
            do {
                try fileManager.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
            } catch {
                print("Error creating image cache directory: \(error)")
            }
        }

        // Drop in-memory images when the system is low on memory (disk cache is kept)
        NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.imageCache.removeAllObjects()
        }
    }
    
    // Get image from cache
    func getImage(for url: URL, targetSize: CGSize? = nil) -> UIImage? {
        let key = cacheKey(for: url, targetSize: targetSize)
        
        // Check memory cache first
        if let cachedImage = imageCache.object(forKey: key as NSString) {
            return cachedImage
        }
        
        // If not in memory, check disk cache
        let fileURL = cacheDirectory.appendingPathComponent(key)
        if fileManager.fileExists(atPath: fileURL.path),
           let data = try? Data(contentsOf: fileURL),
           let raw = UIImage(data: data) {
            // Decode now (we're off the main thread in fetchImage) so the first draw while
            // scrolling doesn't pay for JPEG decoding on the main thread.
            let image = raw.preparingForDisplay() ?? raw
            // Store in memory cache for faster access next time
            imageCache.setObject(image, forKey: key as NSString, cost: Self.decodedCost(of: image))
            return image
        }
        
        return nil
    }
    
    // Store image in cache
    func storeImage(_ image: UIImage, for url: URL, targetSize: CGSize? = nil) {
        let key = cacheKey(for: url, targetSize: targetSize)
        
        // Store in memory cache
        imageCache.setObject(image, forKey: key as NSString, cost: Self.decodedCost(of: image))
        
        // Also store in disk cache
        let fileURL = cacheDirectory.appendingPathComponent(key)
        // JPEG encode + write off the main thread.
        DispatchQueue.global(qos: .utility).async {
            if let data = image.jpegData(compressionQuality: 0.8) {
                try? data.write(to: fileURL)
            }
        }
    }
    
    // Generate a cache key from URL
    /// Keyed by display size so a small thumbnail never gets served to a full-resolution viewer.
    private func cacheKey(for url: URL, targetSize: CGSize? = nil) -> String {
        var key = url.absoluteString.replacingOccurrences(of: "/", with: "_")
        if let size = targetSize {
            key += "@\(Int(size.width))x\(Int(size.height))"
        }
        return key
    }

    /// Approximate decoded bitmap size in bytes, used as the NSCache cost.
    private static func decodedCost(of image: UIImage) -> Int {
        if let cg = image.cgImage {
            return cg.bytesPerRow * cg.height
        }
        let w = image.size.width * image.scale
        let h = image.size.height * image.scale
        return Int(w * h * 4)
    }
    
    // Clear memory cache (but keep disk cache)
    func clearMemoryCache() {
        imageCache.removeAllObjects()
    }
    
    // Clear both memory and disk cache
    func clearAllCache() {
        // Clear memory
        imageCache.removeAllObjects()
        
        // Clear disk
        do {
            try fileManager.removeItem(at: cacheDirectory)
            try fileManager.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        } catch {
            print("Error clearing image cache directory: \(error)")
        }
    }
    
    // MARK: - Single Image Fetch (with deduplication and downsampling)

    private let downloadCoordinator = ImageDownloadCoordinator()

    /// Fetches an image with cache lookup, request deduplication, and optional downsampling.
    func fetchImage(for url: URL, targetSize: CGSize? = nil) async -> UIImage? {
        // Billed Google Place Photo URLs are never fetched: every load costs a Google request.
        if ImageLoadingUtility.isBilledGooglePhotoURL(url.absoluteString) { return nil }
        // Memory hit is cheap; disk read, decode and download all run off the main thread
        // (callers are SwiftUI .task blocks, which inherit the main actor).
        if let cached = memoryImage(for: url, targetSize: targetSize) { return cached }
        if isRecentlyFailed(url) { return nil }
        let maxPixel = targetSize.map { max($0.width, $0.height) * UIScreen.main.scale }

        return await downloadCoordinator.fetch(url: Self.coordinatorURL(url, targetSize)) { [self] in
            await Task.detached(priority: .userInitiated) { [self] () -> UIImage? in
                if let cached = self.getImage(for: url, targetSize: targetSize) { return cached }
                guard let data = await self.downloadData(for: url, maxPixel: maxPixel) else { return nil }
                let image = targetSize.flatMap { Self.downsample(data: data, to: $0) } ?? UIImage(data: data)
                if let image { self.storeImage(image, for: url, targetSize: targetSize) } else { self.markFailed(url) }
                return image
            }.value
        }
    }

    /// Downloads the right-sized variant of the URL (falling back to the original when a transform is rejected),
    /// holding one of a few network slots and recording a signpost interval.
    private func downloadData(for url: URL, maxPixel: CGFloat?) async -> Data? {
        let sized = maxPixel.map { ImageURLSizer.sizedURL(url, maxPixel: $0) } ?? url
        await Self.loadGate.acquire()
        let state = ImagePerf.signposter.beginInterval("imageLoad", id: ImagePerf.signposter.makeSignpostID())
        var data = await Self.requestData(sized)
        if data == nil, sized != url, !Task.isCancelled {
            data = await Self.requestData(url)
            if data != nil { ImageURLSizer.noteTransformRejected(sized) }
        }
        let outcome = data == nil ? "fail" : "ok"
        let host = url.host ?? ""
        ImagePerf.signposter.endInterval("imageLoad", state, "\(outcome, privacy: .public) \(host, privacy: .public)")
        await Self.loadGate.release()
        if data == nil, !Task.isCancelled { markFailed(url) }
        return data
    }

    /// Performs one short-timeout GET through the shared image session; nil on any error or non-2xx status.
    private static func requestData(_ url: URL) async -> Data? {
        do {
            let (data, response) = try await imageSession.data(from: url)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { return nil }
            return data
        } catch {
            return nil
        }
    }

    /// Image session with a raw-bytes URLCache (second cache level) and tight timeouts so dead URLs fail fast.
    private static let imageSession: URLSession = {
        let config = URLSessionConfiguration.default
        config.urlCache = URLCache(memoryCapacity: 16 * 1024 * 1024, diskCapacity: 200 * 1024 * 1024, directory: nil)
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.timeoutIntervalForRequest = 6
        config.timeoutIntervalForResource = 15
        config.httpMaximumConnectionsPerHost = 8
        return URLSession(configuration: config)
    }()

    /// Caps concurrent image downloads so a burst of covers never starves visible tiles.
    private static let loadGate = ImageLoadGate(limit: 6)

    // MARK: - Failure Memo

    private let failureLock = NSLock()
    private var failedAt: [URL: Date] = [:]
    private let failureTTL: TimeInterval = 60

    /// Remembers a URL that just failed so repeated requests (scrolling, re-renders) skip it immediately.
    private func markFailed(_ url: URL) {
        failureLock.lock()
        failedAt[url] = Date()
        failureLock.unlock()
    }

    /// True when the URL failed within the last minute.
    private func isRecentlyFailed(_ url: URL) -> Bool {
        failureLock.lock()
        defer { failureLock.unlock() }
        guard let date = failedAt[url] else { return false }
        if Date().timeIntervalSince(date) < failureTTL { return true }
        failedAt[url] = nil
        return false
    }

    /// Warms the cache for URLs not yet in memory (downsampled to `targetSize`), without blocking the caller.
    /// Downloads are deduplicated with on-screen loads, so a tile that appears mid-prefetch reuses the same request.
    func prefetch(urls: [URL], targetSize: CGSize) {
        let missing = urls.filter { memoryImage(for: $0, targetSize: targetSize) == nil }
        guard !missing.isEmpty else { return }
        Task.detached(priority: .utility) { [self] in
            await withTaskGroup(of: Void.self) { group in
                for url in missing {
                    group.addTask { _ = await self.fetchImage(for: url, targetSize: targetSize) }
                }
            }
        }
    }

    /// Memory-cache-only lookup (no disk I/O), safe on the main thread.
    func memoryImage(for url: URL, targetSize: CGSize? = nil) -> UIImage? {
        imageCache.object(forKey: cacheKey(for: url, targetSize: targetSize) as NSString)
    }

    /// Separate in-flight dedup entries per display size.
    private static func coordinatorURL(_ url: URL, _ targetSize: CGSize?) -> URL {
        guard let size = targetSize else { return url }
        return url.appendingPathComponent("__size_\(Int(size.width))x\(Int(size.height))")
    }

    /// Decodes image data downsampled so its longest side is at most `maxPixelSize` pixels.
    /// Safe to call off the main thread. Falls back to a full decode if ImageIO can't thumbnail the data.
    static func decodeDownsampled(data: Data, maxPixelSize: CGFloat) -> UIImage? {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        if let source = CGImageSourceCreateWithData(data as CFData, options) {
            let downsampleOptions: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
            ]
            if let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, downsampleOptions as CFDictionary) {
                return UIImage(cgImage: cgImage)
            }
        }
        return UIImage(data: data)
    }

    /// Downsamples image data to fit within targetSize without loading full resolution into memory.
    private static func downsample(data: Data, to targetSize: CGSize) -> UIImage? {
        let maxDimension = max(targetSize.width, targetSize.height) * UIScreen.main.scale
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, options) else { return nil }

        let downsampleOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxDimension
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, downsampleOptions as CFDictionary) else { return nil }

        // Redraw into an opaque context to strip the unnecessary alpha channel.
        // CGImageSource preserves RGBA even for opaque sources (JPEGs), which
        // doubles memory usage and triggers an ImageIO warning on JPEG encoding.
        let size = CGSize(width: cgImage.width, height: cgImage.height)
        // Scale 1: `size` is already in pixels. The default (screen scale) made a 3x-wide,
        // 9x-pixel bitmap per thumbnail.
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let drawn = renderer.image { _ in
            UIImage(cgImage: cgImage).draw(in: CGRect(origin: .zero, size: size))
        }
        return drawn
    }

    // MARK: - Batch Loading (Parallel with Caching)
    
    /// Batch load images in parallel with caching
    /// Returns a dictionary mapping URL strings to loaded images
    /// Uses TaskGroup for concurrent downloads - significantly faster than sequential loading
    func loadImages(from urlStrings: [String]) async -> [String: UIImage] {
        var results: [String: UIImage] = [:]
        
        await withTaskGroup(of: (String, UIImage?).self) { group in
            for urlString in urlStrings {
                guard let url = URL(string: urlString) else { continue }
                
                group.addTask {
                    // Check cache first (instant if cached)
                    if let cached = self.getImage(for: url) {
                        return (urlString, cached)
                    }
                    
                    // Download if not cached
                    do {
                        let (data, _) = try await URLSession.shared.data(from: url)
                        if let image = UIImage(data: data) {
                            self.storeImage(image, for: url)
                            return (urlString, image)
                        }
                    } catch {
                        // Silent fail - expected for some URLs
                    }
                    return (urlString, nil)
                }
            }
            
            for await (urlString, image) in group {
                if let image = image {
                    results[urlString] = image
                }
            }
        }
        
        return results
    }
} 