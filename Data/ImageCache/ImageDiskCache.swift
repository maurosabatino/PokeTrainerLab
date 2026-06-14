import CryptoKit
import UIKit

actor ImageDiskCache {
    let directory: URL

    private let session: URLSession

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
        let file = cacheFile(for: url)
        if let data = try? Data(contentsOf: file), let image = UIImage(data: data) {
            return image
        }
        let (data, _) = try await session.data(from: url)
        guard let image = UIImage(data: data) else {
            throw ImageCacheError.invalidImageData
        }
        try? data.write(to: file, options: .atomic)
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
        let files = try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil
        )
        for file in files {
            try? FileManager.default.removeItem(at: file)
        }
    }

    private nonisolated func cacheFile(for url: URL) -> URL {
        let hash = SHA256.hash(data: Data(url.absoluteString.utf8))
        let name = hash.compactMap { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(name)
    }
}

enum ImageCacheError: Error {
    case invalidImageData
}
