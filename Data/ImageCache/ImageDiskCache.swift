import CryptoKit
import ImageIO
import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import UIKit

actor ImageDiskCache {
    /// Default on-disk cap: 512 MiB. Card artwork for a full offline
    /// catalog (possibly several languages) can otherwise grow to
    /// gigabytes with no bound (assessment 2026-12-15, §2.6).
    static let defaultMaxDiskBytes: Int64 = 512 * 1024 * 1024

    let directory: URL
    let maxDiskBytes: Int64

    private let session: URLSession
    private let memoryCache: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.totalCostLimit = 48 * 1024 * 1024
        cache.countLimit = 120
        return cache
    }()

    /// Approximate on-disk size, tracked incrementally so the common
    /// write path does not rescan the whole directory. `nil` until the
    /// first scan (first write over an unknown state, or a prune).
    /// Overwrites of an existing file overcount until the next scan,
    /// which only makes pruning happen slightly early, never late
    /// beyond one write.
    private var knownDiskBytes: Int64?

    /// Downloads already running, by URL. Grid cells and the prefetcher
    /// routinely ask for the same artwork at the same time; without
    /// coalescing each caller started its own download of the same bytes.
    /// The shared task is unstructured, so one caller cancelling (a cell
    /// scrolling away) does not cancel the download for the others.
    private var inFlight: [URL: Task<UIImage, Error>] = [:]

    init(
        directory: URL,
        maxDiskBytes: Int64 = ImageDiskCache.defaultMaxDiskBytes,
        session: URLSession = {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 15
            config.timeoutIntervalForResource = 30
            config.urlCache = nil
            return URLSession(configuration: config)
        }()
    ) {
        self.directory = directory
        self.maxDiskBytes = maxDiskBytes
        self.session = session
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func image(for url: URL) async throws -> UIImage {
        if let image = memoryCache.object(forKey: url as NSURL) {
            return image
        }
        let file = cacheFile(for: url)
        if let image = await Self.decodeFromDisk(file) {
            // Disk read counts as use for LRU ordering. Memory hits do
            // not touch the file: grid scrolling would otherwise turn
            // into a stream of metadata writes on this actor.
            touch(file)
            remember(image, for: url)
            return image
        }
        if let running = inFlight[url] {
            return try await running.value
        }
        let download = Task { try await downloadAndStore(url: url, file: file) }
        inFlight[url] = download
        do {
            let image = try await download.value
            inFlight[url] = nil
            return image
        } catch {
            inFlight[url] = nil
            throw error
        }
    }

    private func downloadAndStore(url: URL, file: URL) async throws -> UIImage {
        let state = PerformanceSignpost.begin("ImageDownload")
        defer { PerformanceSignpost.end("ImageDownload", state) }
        let (data, response) = try await session.data(from: url)
        if let response = response as? HTTPURLResponse, !(200 ..< 300).contains(response.statusCode) {
            throw ImageCacheError.invalidResponse
        }
        guard let image = Self.decodedImage(data) else {
            throw ImageCacheError.invalidImageData
        }
        try data.write(to: file, options: .atomic)
        remember(image, for: url)
        noteWrite(bytes: Int64(data.count), protecting: file)
        return image
    }

    /// Disk-only prefetch: download, validate the image header, write.
    /// No full decode and no memory-cache insertion, so background
    /// prefetch never evicts visible cells or burns CPU on pixels
    /// nobody is looking at yet (performance audit 2026-12-19).
    func prefetch(url: URL) async -> Bool {
        let file = cacheFile(for: url)
        if FileManager.default.fileExists(atPath: file.path) { return true }
        do {
            let (data, response) = try await session.data(from: url)
            if let response = response as? HTTPURLResponse, !(200 ..< 300).contains(response.statusCode) {
                return false
            }
            guard Self.isDecodableImage(data) else { return false }
            try data.write(to: file, options: .atomic)
            noteWrite(bytes: Int64(data.count), protecting: file)
            return true
        } catch {
            return false
        }
    }

    func isCached(url: URL) -> Bool {
        FileManager.default.fileExists(atPath: cacheFile(for: url).path)
    }

    /// Batch probe in one actor hop. The prefetcher checks thousands of
    /// URLs before a bulk download; one `isCached` await per URL serialised
    /// that check behind every other cache operation.
    func cachedURLs(among urls: [URL]) -> Set<URL> {
        Set(urls.filter { isCached(url: $0) })
    }

    var cachedCount: Int {
        (try? FileManager.default.contentsOfDirectory(atPath: directory.path))?.count ?? 0
    }

    /// Total bytes currently occupied on disk by cached images.
    /// Scans the directory; call it when showing the value (e.g. in
    /// Settings), not per image. UI wiring is intentionally left to
    /// the Settings feature (see Docs/assessment-checklist.md).
    var diskUsageBytes: Int64 {
        cachedFiles().reduce(0) { $0 + $1.size }
    }

    /// Bytes occupied by the given URLs when cached (deduplicated).
    /// Lets Settings split set logos/symbols from card artwork even
    /// though cache files are hash-named with no category metadata.
    func usageBytes(for urls: [URL]) -> Int64 {
        var seen: Set<URL> = []
        var total: Int64 = 0
        for url in urls where seen.insert(url).inserted {
            let values = try? cacheFile(for: url).resourceValues(forKeys: [.fileSizeKey])
            total += Int64(values?.fileSize ?? 0)
        }
        return total
    }

    /// Evicts least-recently-used files until the cache is within
    /// `maxDiskBytes`. Runs automatically after writes that cross the
    /// cap; call explicitly to shrink a pre-existing over-cap cache
    /// (e.g. once at launch) without waiting for the next download.
    func enforceDiskCap() {
        pruneToCap(protecting: nil)
    }

    func clearCache() throws {
        for task in inFlight.values { task.cancel() }
        inFlight.removeAll()
        memoryCache.removeAllObjects()
        let files = try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil
        )
        for file in files {
            try? FileManager.default.removeItem(at: file)
        }
        knownDiskBytes = 0
    }

    // MARK: - Disk cap (LRU)

    private struct CachedFile {
        let url: URL
        let size: Int64
        let modifiedAt: Date
    }

    private func noteWrite(bytes: Int64, protecting file: URL) {
        knownDiskBytes? += bytes
        // Unknown state (first write of this process) or over the cap:
        // scan once and evict oldest-first. The just-written file is
        // protected so a single image larger than the cap is kept
        // instead of being downloaded and immediately deleted.
        if knownDiskBytes == nil || (knownDiskBytes ?? 0) > maxDiskBytes {
            pruneToCap(protecting: file)
        }
    }

    private func pruneToCap(protecting protectedFile: URL?) {
        let files = cachedFiles()
        var totalBytes = files.reduce(0) { $0 + $1.size }
        if totalBytes > maxDiskBytes {
            for file in files.sorted { $0.modifiedAt < $1.modifiedAt } {
                if totalBytes <= maxDiskBytes {
                    break
                }
                if file.url == protectedFile {
                    continue
                }
                if (try? FileManager.default.removeItem(at: file.url)) != nil {
                    totalBytes -= file.size
                }
            }
        }
        knownDiskBytes = totalBytes
    }

    private func cachedFiles() -> [CachedFile] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: keys
        ) else {
            return []
        }
        return urls.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true else {
                return nil
            }
            return CachedFile(
                url: url,
                size: Int64(values.fileSize ?? 0),
                modifiedAt: values.contentModificationDate ?? .distantPast
            )
        }
    }

    /// Marks a file as recently used by refreshing its modification
    /// date, which is the LRU ordering key. Reading size/timestamps of
    /// files inside the app container is declared in
    /// Resources/PrivacyInfo.xcprivacy (reason C617.1).
    private func touch(_ file: URL) {
        try? FileManager.default.setAttributes(
            [.modificationDate: Date()],
            ofItemAtPath: file.path
        )
    }

    /// Disk read + decode off this actor, so a visible cell never queues
    /// behind a background decode (performance audit 2026-12-19).
    private nonisolated static func decodeFromDisk(_ file: URL) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            guard let data = try? Data(contentsOf: file) else { return nil }
            return decodedImage(data)
        }.value
    }

    private nonisolated static func isDecodableImage(_ data: Data) -> Bool {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return false }
        return CGImageSourceGetCount(source) > 0
    }

    /// Decode outside the main actor and bound oversized artwork before SwiftUI displays it.
    private nonisolated static func decodedImage(_ data: Data) -> UIImage? {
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

extension ImageDiskCache: PTLImageLoading {}
