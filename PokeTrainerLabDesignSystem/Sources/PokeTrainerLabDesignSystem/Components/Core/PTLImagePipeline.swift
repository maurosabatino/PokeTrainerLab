import ImageIO
import SwiftUI
import UIKit

/// Display-size bucket an image is decoded for (performance audit
/// 2026-12-19). Decoding every surface at the fullscreen cap made a
/// 3-column grid cell cost ~7 MB of RAM, so the memory cache held only
/// a handful of cards and scrolling re-decoded from disk constantly.
/// Buckets bound the longest decoded edge: grid/row thumbnails and set
/// logos, detail heroes, and the fullscreen card (pinch zoom included).
/// The original bytes stay shared on disk; only the decoded bitmap and
/// its memory-cache entry are per bucket.
public enum PTLImageDisplayBucket: String, CaseIterable, Hashable, Sendable {
    case thumbnail
    case detail
    case fullscreen

    /// Longest edge, in pixels, the decoded bitmap may have.
    public var maxPixelSize: Int {
        switch self {
        case .thumbnail: 512
        case .detail: 1024
        case .fullscreen: 1600
        }
    }

    /// Smallest bucket that covers a target size in points at the given
    /// display scale. A missing or degenerate size falls back to
    /// `.detail`: sharp on single surfaces without paying fullscreen.
    public static func bucket(forTargetSize targetSize: CGSize?, scale: CGFloat) -> PTLImageDisplayBucket {
        guard let targetSize else { return .detail }
        let longestEdge = max(targetSize.width, targetSize.height) * max(scale, 1)
        guard longestEdge > 0, longestEdge.isFinite else { return .detail }
        if longestEdge <= CGFloat(thumbnail.maxPixelSize) { return .thumbnail }
        if longestEdge <= CGFloat(detail.maxPixelSize) { return .detail }
        return .fullscreen
    }

    /// Memory-cache key: the same URL decoded for two buckets is two
    /// entries, so a grid cell never evicts (or is served) the
    /// fullscreen bitmap, and vice versa.
    public func cacheKey(for url: URL) -> String {
        "\(rawValue)|\(url.absoluteString)"
    }
}

/// Why the image is being loaded. `.visible` work (a cell on screen)
/// runs ahead of `.prefetch` work (disk-only warming nobody is looking
/// at yet); the pipeline maps it onto download/decode task priority.
/// When a visible request joins a download a prefetch already started
/// (or vice versa) the first waiter's priority stands — the bytes are
/// shared either way.
public enum PTLImagePriority: Hashable, Sendable {
    case visible
    case prefetch

    public var taskPriority: TaskPriority {
        switch self {
        case .visible: .userInitiated
        case .prefetch: .background
        }
    }
}

/// The one typed way to ask the image pipeline for an image: the
/// candidate URLs in fallback order, the display intent (bucket, or a
/// target size the bucket is derived from), and the priority. Call
/// sites declare intent only — trying candidates in order, caching,
/// downsampling and cancellation are the pipeline's job, never the
/// caller's. Candidates are deduplicated keeping first-seen order, so
/// a chain that repeats a URL never retries the same failing fetch.
public struct PTLImageRequest: Hashable, Sendable {
    public let candidates: [URL]
    public let bucket: PTLImageDisplayBucket
    public let priority: PTLImagePriority

    public init(
        candidates: [URL],
        bucket: PTLImageDisplayBucket = .thumbnail,
        priority: PTLImagePriority = .visible
    ) {
        var seen: Set<URL> = []
        self.candidates = candidates.filter { seen.insert($0).inserted }
        self.bucket = bucket
        self.priority = priority
    }

    public init(
        url: URL?,
        bucket: PTLImageDisplayBucket = .thumbnail,
        priority: PTLImagePriority = .visible
    ) {
        self.init(candidates: [url].compactMap { $0 }, bucket: bucket, priority: priority)
    }

    /// Target-size intent: the bucket is derived from the size in
    /// points the image will occupy at the given display scale.
    public init(
        candidates: [URL],
        targetSize: CGSize,
        scale: CGFloat = 3,
        priority: PTLImagePriority = .visible
    ) {
        self.init(
            candidates: candidates,
            bucket: PTLImageDisplayBucket.bucket(forTargetSize: targetSize, scale: scale),
            priority: priority
        )
    }

    public init(
        url: URL?,
        targetSize: CGSize,
        scale: CGFloat = 3,
        priority: PTLImagePriority = .visible
    ) {
        self.init(
            candidates: [url].compactMap { $0 },
            targetSize: targetSize,
            scale: scale,
            priority: priority
        )
    }

    /// Disk-only warming request. The bucket carries no meaning for
    /// prefetch (original bytes are stored, nothing is decoded), so
    /// callers state the intent instead of inventing a bucket.
    public static func prefetch(candidates: [URL]) -> PTLImageRequest {
        PTLImageRequest(candidates: candidates, bucket: .thumbnail, priority: .prefetch)
    }

    public static func prefetch(url: URL) -> PTLImageRequest {
        .prefetch(candidates: [url])
    }
}

/// On-disk occupancy of the pipeline's cache, for Settings/Profile.
/// `totalBytes` scans the cache directory: ask when displaying the
/// value, not per image.
public struct PTLImageCacheUsage: Equatable, Sendable {
    public let totalBytes: Int64
    public let fileCount: Int

    public init(totalBytes: Int64, fileCount: Int) {
        self.totalBytes = totalBytes
        self.fileCount = fileCount
    }

    public static let zero = PTLImageCacheUsage(totalBytes: 0, fileCount: 0)
}

public enum PTLImagePipelineError: Error, Equatable, Sendable {
    case noCandidates
    case invalidResponse
    case invalidImageData
}

/// The single image service boundary. DesignSystem stays
/// dependency-free: the app injects its disk-backed pipeline
/// (`ImagePipeline`, app target) through the environment, and every
/// consumer — `CachedAsyncImage`, the prefetch use case, Offline,
/// Settings — goes through this API instead of touching cache
/// internals.
///
/// Callers use the request-level API (`image(for:)`, `prefetch(_:)`,
/// `isCached(_:)` in the extension below), which owns the candidate
/// fallback chain. The candidate-level requirements are the conformer
/// surface: one URL, already chosen by the chain. A conformer owns
/// memory/disk caching, downsampling to the bucket, download
/// coalescing with refcounted cancellation, and cache accounting.
public protocol PTLImagePipeline: Sendable {
    /// Decoded image for one candidate URL, downsampled to `bucket`.
    func image(
        forCandidate url: URL,
        bucket: PTLImageDisplayBucket,
        priority: PTLImagePriority
    ) async throws -> UIImage

    /// Disk-only warming for one candidate URL: download, validate,
    /// store the original bytes. No decode, no memory-cache entry.
    /// Returns whether the bytes are on disk afterwards.
    func prefetchCandidate(_ url: URL, priority: PTLImagePriority) async -> Bool

    func isCached(url: URL) async -> Bool

    /// Batch probe: which of `urls` are already on disk, in one hop.
    func cachedURLs(among urls: [URL]) async -> Set<URL>

    func usage() async -> PTLImageCacheUsage

    /// Bytes occupied by the given URLs when cached (deduplicated).
    /// Lets Settings split set logos/symbols from card artwork even
    /// though cache files carry no category metadata.
    func usageBytes(for urls: [URL]) async -> Int64

    /// Deletes every cached file and decoded bitmap, cancelling
    /// in-flight downloads.
    func clearCache() async throws

    /// Evicts least-recently-used files until within the disk cap.
    func enforceDiskCap() async
}

public extension PTLImagePipeline {
    /// First candidate that loads wins; failures are never cached, so
    /// a candidate that appears upstream later is picked up on the
    /// next request. Cancellation stops the chain instead of trying
    /// the remaining candidates for nobody.
    func image(for request: PTLImageRequest) async throws -> UIImage {
        var lastError: Error = PTLImagePipelineError.noCandidates
        for candidate in request.candidates {
            do {
                return try await image(
                    forCandidate: candidate,
                    bucket: request.bucket,
                    priority: request.priority
                )
            } catch {
                if Task.isCancelled || error is CancellationError {
                    throw CancellationError()
                }
                lastError = error
            }
        }
        throw lastError
    }

    /// Warms the disk cache for the first candidate that can be
    /// fetched, mirroring `image(for:)` without decoding. Bulk
    /// callers that want every candidate of a chain on disk (set
    /// branding) issue one single-candidate request per URL.
    func prefetch(_ request: PTLImageRequest) async -> Bool {
        for candidate in request.candidates {
            if Task.isCancelled { return false }
            if await prefetchCandidate(candidate, priority: request.priority) {
                return true
            }
        }
        return false
    }

    /// Whether any candidate is already on disk.
    func isCached(_ request: PTLImageRequest) async -> Bool {
        for candidate in request.candidates where await isCached(url: candidate) {
            return true
        }
        return false
    }
}

/// Shared decode step for every pipeline: downsample to the bucket's
/// longest edge while decoding, so grid cells never materialise the
/// fullscreen bitmap.
public enum PTLImageDecoder {
    public static func decodedImage(_ data: Data, maxPixelSize: Int) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceShouldCacheImmediately: true,
                  kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
              ] as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }

    /// Header-level validity check for bytes that will be stored
    /// without decoding (prefetch): decodable container, at least one
    /// image inside.
    public static func isDecodableImage(_ data: Data) -> Bool {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return false }
        return CGImageSourceGetCount(source) > 0
    }
}

/// No-cache pipeline: download + downsample, retains nothing. This is
/// the environment default so previews and the bundled environment
/// render real artwork without a disk cache, and the app's fallback
/// if the caches directory cannot be resolved. Prefetch reports
/// failure because nothing is retained to warm.
public actor PTLTransientImagePipeline: PTLImagePipeline {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func image(
        forCandidate url: URL,
        bucket: PTLImageDisplayBucket,
        priority _: PTLImagePriority
    ) async throws -> UIImage {
        let (data, response) = try await session.data(from: url)
        if let response = response as? HTTPURLResponse, !(200 ..< 300).contains(response.statusCode) {
            throw PTLImagePipelineError.invalidResponse
        }
        guard let decoded = PTLImageDecoder.decodedImage(data, maxPixelSize: bucket.maxPixelSize) else {
            throw PTLImagePipelineError.invalidImageData
        }
        return decoded
    }

    public func prefetchCandidate(_: URL, priority _: PTLImagePriority) async -> Bool { false }

    public func isCached(url _: URL) async -> Bool { false }

    public func cachedURLs(among _: [URL]) async -> Set<URL> { [] }

    public func usage() async -> PTLImageCacheUsage { .zero }

    public func usageBytes(for _: [URL]) async -> Int64 { 0 }

    public func clearCache() async throws {}

    public func enforceDiskCap() async {}
}

private struct PTLImagePipelineKey: EnvironmentKey {
    static var defaultValue: any PTLImagePipeline { PTLTransientImagePipeline() }
}

public extension EnvironmentValues {
    /// The app's image pipeline. Defaults to the transient no-cache
    /// pipeline (previews, bundled environment); the app injects its
    /// disk-backed pipeline at the root.
    var ptlImagePipeline: any PTLImagePipeline {
        get { self[PTLImagePipelineKey.self] }
        set { self[PTLImagePipelineKey.self] = newValue }
    }
}
