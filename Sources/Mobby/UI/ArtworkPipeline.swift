import AppKit
import ImageIO
import Foundation

/// Decodes and downsamples album artwork **off the main thread** via ImageIO
/// to prevent fullscreen high-memory softlocks (Atoll Issue #791) and keep idle RAM < 40 MB.
actor ArtworkPipeline {
    static let shared = ArtworkPipeline()

    private let cache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 8
        return c
    }()

    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        config.requestCachePolicy = .returnCacheDataElseLoad
        return URLSession(configuration: config)
    }()

    func image(from data: Data, key: String, maxPixelSize: CGFloat = 512) -> NSImage? {
        let cacheKey = "\(key)|\(Int(maxPixelSize))" as NSString
        if let cached = cache.object(forKey: cacheKey) {
            return cached
        }
        guard let downsampled = Self.downsample(data: data, maxPixelSize: maxPixelSize) else {
            return nil
        }
        cache.setObject(downsampled, forKey: cacheKey)
        return downsampled
    }

    func image(from url: URL, key: String, maxPixelSize: CGFloat = 512) async -> NSImage? {
        let cacheKey = "\(key)|\(url.absoluteString)|\(Int(maxPixelSize))" as NSString
        if let cached = cache.object(forKey: cacheKey) {
            return cached
        }
        guard url.scheme == "https" || url.scheme == "http" else {
            return nil
        }
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let downsampled = Self.downsample(data: data, maxPixelSize: maxPixelSize) else {
                return nil
            }
            cache.setObject(downsampled, forKey: cacheKey)
            return downsampled
        } catch {
            return nil
        }
    }

    func clearCache() {
        cache.removeAllObjects()
    }

    private static func downsample(data: Data, maxPixelSize: CGFloat) -> NSImage? {
        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary) else {
            return nil
        }
        let thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions as CFDictionary) else {
            return nil
        }
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }
}
