import CryptoKit
import ImageIO
import UIKit

actor ImageDiskCache {
    let directory: URL

    private let session: URLSession
    private let memoryCache: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.totalCostLimit = 48 * 1024 * 1024
        cache.countLimit = 120
        return cache
    }()

    init(directory: URL, session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 30
        return URLSession(configuration: config)
    }()) {
        self.directory = directory
        self.session = session
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func image(for url: URL) async throws -> UIImage {
        if let image = memoryCache.object(forKey: url as NSURL) {
            return image
        }
        let file = cacheFile(for: url)
        if let data = try? Data(contentsOf: file), let image = decodedImage(data) {
            remember(image, for: url)
            return image
        }
        let (data, response) = try await session.data(from: url)
        try Task.checkCancellation()
        if let response = response as? HTTPURLResponse, !(200 ..< 300).contains(response.statusCode) {
            throw ImageCacheError.invalidResponse
        }
        guard let image = decodedImage(data) else {
            throw ImageCacheError.invalidImageData
        }
        try data.write(to: file, options: .atomic)
        remember(image, for: url)
        return image
    }

    func prefetch(url: URL) async -> Bool {
        do {
            _ = try await image(for: url)
            return true
        } catch {
            return false
        }
    }

    func isCached(url: URL) -> Bool {
        FileManager.default.fileExists(atPath: cacheFile(for: url).path)
    }

    var cachedCount: Int {
        (try? FileManager.default.contentsOfDirectory(atPath: directory.path))?.count ?? 0
    }

    func clearCache() throws {
        memoryCache.removeAllObjects()
        let files = try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil
        )
        for file in files {
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// Decode outside the main actor and bound oversized artwork before SwiftUI displays it.
    private func decodedImage(_ data: Data) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceShouldCacheImmediately: true,
                  kCGImageSourceThumbnailMaxPixelSize: 1600
              ] as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }

    private func remember(_ image: UIImage, for url: URL) {
        let cost = image.cgImage.map { $0.bytesPerRow * $0.height } ?? 0
        memoryCache.setObject(image, forKey: url as NSURL, cost: cost)
    }

    private nonisolated func cacheFile(for url: URL) -> URL {
        let hash = SHA256.hash(data: Data(url.absoluteString.utf8))
        let name = hash.compactMap { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(name)
    }
}

enum ImageCacheError: Error {
    case invalidImageData
    case invalidResponse
}
