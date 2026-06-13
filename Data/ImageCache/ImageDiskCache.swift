import UIKit

actor ImageDiskCache {
    let directory: URL
    private let urlCache: URLCache
    private let session: URLSession

    init(directory: URL, capacityMB: Int = 500) {
        self.directory = directory
        let cache = URLCache(
            memoryCapacity: 50 * 1024 * 1024,
            diskCapacity: capacityMB * 1024 * 1024,
            directory: directory
        )
        self.urlCache = cache
        let config = URLSessionConfiguration.default
        config.urlCache = cache
        config.requestCachePolicy = .returnCacheDataElseLoad
        self.session = URLSession(configuration: config)
    }

    func image(for url: URL) async throws -> UIImage {
        let (data, _) = try await session.data(from: url)
        guard let image = UIImage(data: data) else {
            throw ImageCacheError.invalidImageData
        }
        return image
    }

    func prefetch(url: URL) async {
        _ = try? await image(for: url)
    }

    nonisolated func isCached(url: URL) -> Bool {
        urlCache.cachedResponse(for: URLRequest(url: url)) != nil
    }
}

enum ImageCacheError: Error {
    case invalidImageData
}
