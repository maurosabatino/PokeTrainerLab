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
    /// List rows and other small surfaces (card art at most ~61pt
    /// tall, sprites/logos at most ~85pt): 256px covers them at 3x
    /// with a quarter of the decoded area of `.thumbnail`, so a long
    /// list keeps far more rows in the memory cache (slice J).
    case rowThumbnail
    /// Three-column mosaic cells: ~134x187pt on the widest iPhone
    /// is ~561px on the long edge at 3x, so 512 stays the grid cap —
    /// lowering it would visibly soften artwork, raising it would
    /// only cost memory.
    case thumbnail
    case detail
    case fullscreen

    /// Longest edge, in pixels, the decoded bitmap may have.
    public var maxPixelSize: Int {
        switch self {
        case .rowThumbnail: 256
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
        if longestEdge <= CGFloat(rowThumbnail.maxPixelSize) { return .rowThumbnail }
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
/// at yet); the pipeline maps it onto download/decode task priority
/// and onto the shared download gate's grant order. When a visible
/// request joins a download a prefetch already queued, the queued
/// download is promoted; one already running keeps its task priority
/// — the bytes are shared either way.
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

/// Bounded lookahead window for scroll-driven prefetch (slice J):
/// the URLs just past the furthest materialised cell, nothing else.
/// Prefetching the whole set on open competed with the visible cells
/// and downloaded artwork nobody scrolled to; warming only the next
/// `lookahead` items (about six mosaic rows) keeps the work
/// subordinate to what is on screen. The caller cancels and
/// recomputes the window as the anchor moves, so a fast fling never
/// queues the whole set behind the visible downloads — and every
/// request still goes through the pipeline at `.prefetch` priority,
/// behind visible work in the shared download gate.
public enum PTLImagePrefetchWindow {
    /// Items warmed past the anchor: ~6 rows of the 3-column mosaic,
    /// ~2 screens of list rows. Deliberately small; the window is
    /// recomputed as scrolling advances.
    public static let lookahead = 18

    /// Deduplicated URLs in `(anchor, anchor + lookahead]`, skipping
    /// items without artwork. An anchor outside the list (stale
    /// index after a filter change) yields an empty window.
    public static func urls(
        in candidates: [URL?],
        after anchor: Int,
        lookahead: Int = lookahead
    ) -> [URL] {
        let anchorURL = candidates.indices.contains(anchor) ? candidates[anchor] : nil
        return urls(in: candidates, after: anchor, lookahead: lookahead, getURL: { $0 })
            .filter { $0 != anchorURL }
    }

    /// Resolve artwork only for the slice that the user is approaching.
    public static func urls<Element>(
        in items: [Element], after anchor: Int, lookahead: Int = lookahead,
        getURL: (Element) -> URL?
    ) -> [URL] {
        guard anchor >= 0, anchor < items.count, lookahead > 0 else {
            return []
        }
        var seen: Set<URL> = []
        return items[(anchor + 1)...]
            .prefix(lookahead)
            .compactMap(getURL)
            .filter { seen.insert($0).inserted }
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
    /// A definitive HTTP 404 or 410; distinct from throttling/temporary errors.
    case notFound
    case invalidImageData
    /// Body exceeded `PTLImageDecoder.maximumDownloadBytes` while
    /// streaming; the download was aborted, nothing was stored.
    case responseTooLarge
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

    // MARK: Chain-winner memory

    /// The candidate that won this exact chain last time, if the
    /// conformer remembers one. Set-branding chains (localised logo
    /// -> English logo -> symbol -> parent set) routinely start with
    /// candidates that 404 forever; without memory every cell and
    /// every prefetch pass re-requests those dead URLs before
    /// reaching the asset that exists (performance audit
    /// 2026-12-19). The chain itself is the identity: a changed
    /// candidate list (new set metadata, language switch) is a
    /// different chain and starts unremembered. Conformers that
    /// retain nothing use the default no-memory implementation.
    func rememberedWinner(for candidates: [URL]) async -> URL?

    /// Records `winner` as the candidate that satisfied `candidates`.
    /// Only called for a winner that is not the first candidate:
    /// when the first candidate wins there is no dead prefix to skip.
    func rememberWinner(_ winner: URL, for candidates: [URL]) async

    /// Drops the remembered winner for `candidates` (it failed
    /// definitively, or the first candidate wins again), so the next
    /// request walks the chain in its declared order.
    func forgetWinner(for candidates: [URL]) async
}

/// A chain reordered winner-first, plus the winner it came from
/// (`nil` for single-candidate chains and unremembered chains,
/// which keep their declared order).
private struct WinnerFirstChain {
    let candidates: [URL]
    let remembered: URL?
}

public extension PTLImagePipeline {
    /// Default chain-winner memory: none. The disk-backed conformer
    /// overrides these with a persistent store; the transient
    /// pipeline retains nothing, winners included.
    func rememberedWinner(for _: [URL]) async -> URL? { nil }

    func rememberWinner(_: URL, for _: [URL]) async {}

    func forgetWinner(for _: [URL]) async {}

    /// First candidate that loads wins, starting from the remembered
    /// winner when there is one, so the dead prefix of a branding
    /// chain is not re-requested on every cell. If the remembered
    /// winner now fails, the rest of the chain is walked in declared
    /// order in the same request; a definitive failure (non-2xx or
    /// undecodable bytes, as opposed to a transient network error)
    /// also forgets it, while a later success replaces it. A success
    /// by the first candidate clears any memory: there is no dead
    /// prefix left to skip. Cancellation stops the chain instead of
    /// trying the remaining candidates for nobody, and never touches
    /// the memory.
    func image(for request: PTLImageRequest) async throws -> UIImage {
        let ordered = await winnerFirst(request.candidates)
        var lastError: Error = PTLImagePipelineError.noCandidates
        var winnerFailedDefinitively = false
        for candidate in ordered.candidates {
            do {
                let image = try await image(
                    forCandidate: candidate,
                    bucket: request.bucket,
                    priority: request.priority
                )
                await recordOutcome(winner: candidate, chain: request.candidates)
                return image
            } catch {
                if Task.isCancelled || error is CancellationError {
                    throw CancellationError()
                }
                if candidate == ordered.remembered, Self.isDefinitiveFailure(error) {
                    winnerFailedDefinitively = true
                }
                lastError = error
            }
        }
        if winnerFailedDefinitively {
            await forgetWinner(for: request.candidates)
        }
        throw lastError
    }

    /// Warms the disk cache for the first candidate that can be
    /// fetched, mirroring `image(for:)` without decoding: remembered
    /// winner first, stop at the first success, record the winner.
    /// A set-branding chain is therefore one prefetch request, not
    /// one per candidate. Prefetch failure carries no error kind, so
    /// it never forgets a winner (the device may simply be offline);
    /// the next pass retries the winner first and a later success
    /// replaces it.
    func prefetch(_ request: PTLImageRequest) async -> Bool {
        let ordered = await winnerFirst(request.candidates)
        for candidate in ordered.candidates {
            if Task.isCancelled { return false }
            if await prefetchCandidate(candidate, priority: request.priority) {
                await recordOutcome(winner: candidate, chain: request.candidates)
                return true
            }
        }
        return false
    }

    /// Whether any candidate is already on disk, probing the
    /// remembered winner first (the likeliest hit).
    func isCached(_ request: PTLImageRequest) async -> Bool {
        for candidate in await winnerFirst(request.candidates).candidates
        where await isCached(url: candidate) {
            return true
        }
        return false
    }

    private func winnerFirst(_ candidates: [URL]) async -> WinnerFirstChain {
        guard candidates.count > 1,
              let winner = await rememberedWinner(for: candidates),
              winner != candidates.first,
              candidates.contains(winner) else {
            return WinnerFirstChain(candidates: candidates, remembered: nil)
        }
        return WinnerFirstChain(
            candidates: [winner] + candidates.filter { $0 != winner },
            remembered: winner
        )
    }

    /// Persists the outcome of a walked chain: a non-first winner is
    /// remembered, a first-candidate winner clears any stale memory.
    /// Single-candidate chains record nothing.
    private func recordOutcome(winner: URL, chain: [URL]) async {
        guard chain.count > 1 else { return }
        if winner == chain.first {
            await forgetWinner(for: chain)
        } else {
            await rememberWinner(winner, for: chain)
        }
    }

    /// The asset itself is gone or broken, as opposed to the network
    /// being unreachable: only this invalidates a remembered winner
    /// when no candidate succeeds.
    private static func isDefinitiveFailure(_ error: Error) -> Bool {
        guard let pipelineError = error as? PTLImagePipelineError else { return false }
        return pipelineError == .invalidResponse
            || pipelineError == .notFound
            || pipelineError == .invalidImageData
            || pipelineError == .responseTooLarge
    }
}

/// Shared decode step for every pipeline: downsample to the bucket's
/// longest edge while decoding, so grid cells never materialise the
/// fullscreen bitmap.
///
/// Decompression-bomb bounds: a small file can declare enormous pixel
/// dimensions, and thumbnail creation may still decode the full frame
/// internally for some formats. Bytes, per-side dimension and total
/// pixel count are therefore capped from the header *before* any
/// decode, and the requested thumbnail edge is clamped.
public enum PTLImageDecoder {
    /// Per-file download/storage cap. Card artwork and set branding
    /// are well under 1 MB; 12 MB is generous headroom, not a target.
    public static let maximumDownloadBytes = 12 * 1024 * 1024
    /// Longest declared side, in pixels.
    public static let maximumPixelDimension = 8_192
    /// Declared width x height ceiling (32 MP).
    public static let maximumPixelCount = 32_000_000
    /// Ceiling for a decoded thumbnail edge, whatever the caller asks.
    public static let maximumDecodedPixelSize = 2_048

    // ImageIO decodes synchronously and may block in VideoToolbox for AVIF.
    // Never consume Swift's cooperative executor with those blocking calls.
    // ISO BMFF containers (including AVIF/HEIF) have their own serial lane.
    private static let ordinaryDecodeQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "PTL.image.decode"
        queue.maxConcurrentOperationCount = 2
        queue.qualityOfService = .userInitiated
        return queue
    }()
    private static let containerDecodeQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "PTL.image.decode.container"
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .userInitiated
        return queue
    }()

    private final class DecodeCancellation: @unchecked Sendable {
        private let lock = NSLock()
        private var value = false
        func cancel() { lock.withLock { value = true } }
        var isCancelled: Bool { lock.withLock { value } }
    }

    public static func decode(
        _ data: Data, maxPixelSize: Int, region: PTLPublishedArtworkRegion? = nil
    ) async -> UIImage? {
        guard !Task.isCancelled, data.count <= maximumDownloadBytes else { return nil }
        let box = DecodeCancellation()
        let isContainer = data.count >= 8 && data.dropFirst(4).prefix(4).elementsEqual([102, 116, 121, 112])
        let queue = isContainer ? containerDecodeQueue : ordinaryDecodeQueue
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                queue.addOperation {
                    guard !box.isCancelled else { continuation.resume(returning: nil); return }
                    let image = autoreleasepool {
                        decodedImage(data, maxPixelSize: maxPixelSize, region: region)
                    }
                    continuation.resume(returning: box.isCancelled ? nil : image)
                }
            }
        } onCancel: { box.cancel() }
    }

    public static func decodedImage(
        _ data: Data, maxPixelSize: Int, region: PTLPublishedArtworkRegion? = nil
    ) -> UIImage? {
        guard data.count <= maximumDownloadBytes,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              hasBoundedDimensions(source)
        else { return nil }
        if let region, pixelSize(of: source) != region.sourceSize { return nil }
        let clamped = min(max(maxPixelSize, 1), maximumDecodedPixelSize)
        let thumbnailSize = region?.compositePixelSize(for: clamped) ?? clamped
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: thumbnailSize
        ] as CFDictionary) else { return nil }
        if let region {
            guard let cropped = region.crop(image) else { return nil }
            return UIImage(cgImage: cropped)
        }
        return UIImage(cgImage: image)
    }

    /// Header-level validity check for bytes that will be stored
    /// without decoding (prefetch): decodable container, at least one
    /// image inside, within the byte/dimension caps above.
    public static func isDecodableImage(_ data: Data) -> Bool {
        guard data.count <= maximumDownloadBytes,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0
        else { return false }
        return hasBoundedDimensions(source)
    }

    /// Declared pixel size from the header, without decoding pixels.
    public static func pixelSize(of data: Data) -> CGSize? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        return pixelSize(of: source)
    }

    private static func hasBoundedDimensions(_ source: CGImageSource) -> Bool {
        guard let size = pixelSize(of: source) else { return false }
        return isBoundedPixelSize(width: Int(size.width), height: Int(size.height))
    }

    static func isBoundedPixelSize(width: Int, height: Int) -> Bool {
        guard width > 0, height > 0,
              width <= maximumPixelDimension,
              height <= maximumPixelDimension
        else { return false }
        // Both sides are capped above, so this cannot overflow.
        return width * height <= maximumPixelCount
    }

    private static func pixelSize(of source: CGImageSource) -> CGSize? {
        guard CGImageSourceGetCount(source) > 0,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil)
                as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? NSNumber,
              let height = properties[kCGImagePropertyPixelHeight] as? NSNumber
        else { return nil }
        return CGSize(width: width.doubleValue, height: height.doubleValue)
    }
}

/// The one image download path for both pipelines (disk-backed in the
/// app target, transient here): streamed with the per-file byte cap,
/// HTTPS only (initial URL and every redirect hop — image hosts are
/// not fixed, so cross-host CDN redirects stay allowed, but never a
/// downgrade to HTTP and never with embedded credentials), redirect
/// count capped. Sessions are ephemeral with request+resource
/// timeouts unless a caller injects its own (tests).
public enum PTLImageDownload {
    public static let maximumRedirects = 5

    public static func ephemeralSession(
        timeoutForRequest: TimeInterval = 15,
        timeoutForResource: TimeInterval = 30
    ) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeoutForRequest
        configuration.timeoutIntervalForResource = timeoutForResource
        configuration.waitsForConnectivity = false
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }

    public static func data(session: URLSession, url: URL) async throws -> Data {
        let result = try await inspect(session: session, url: url)
        if result.statusCode == 404 || result.statusCode == 410 { throw PTLImagePipelineError.notFound }
        guard (200..<300).contains(result.statusCode) else { throw PTLImagePipelineError.invalidResponse }
        return result.data
    }

    /// Diagnostic-only response inspection; avoids reading error-page bodies.
    public static func inspect(session: URLSession, url: URL) async throws -> (statusCode: Int, data: Data) {
        guard Self.isAllowedImageURL(url) else {
            throw PTLImagePipelineError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        let delegate = PTLImageRedirectDelegate()
        let (bytes, response) = try await session.bytes(for: request, delegate: delegate)
        guard let http = response as? HTTPURLResponse else { throw PTLImagePipelineError.invalidResponse }
        if !(200..<300).contains(http.statusCode) { return (http.statusCode, Data()) }
        if response.expectedContentLength > Int64(PTLImageDecoder.maximumDownloadBytes) {
            throw PTLImagePipelineError.responseTooLarge
        }
        var data = Data()
        data.reserveCapacity(min(PTLImageDecoder.maximumDownloadBytes, 256 * 1024))
        var chunk: [UInt8] = []
        chunk.reserveCapacity(64 * 1024)
        for try await byte in bytes {
            chunk.append(byte)
            if data.count + chunk.count > PTLImageDecoder.maximumDownloadBytes {
                throw PTLImagePipelineError.responseTooLarge
            }
            if chunk.count == 64 * 1024 {
                data.append(contentsOf: chunk)
                chunk.removeAll(keepingCapacity: true)
            }
        }
        data.append(contentsOf: chunk)
        return (http.statusCode, data)
    }

    static func isAllowedImageURL(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https"
            && url.user == nil
            && url.password == nil
            && !(url.host ?? "").isEmpty
    }
}

/// Per-request redirect gate for image downloads: HTTPS hops only,
/// bounded count. Refusing a hop surfaces the 3xx, which the caller
/// maps to `invalidResponse` and the candidate chain moves on.
private final class PTLImageRedirectDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private var redirectCount = 0

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        redirectCount += 1
        guard redirectCount <= PTLImageDownload.maximumRedirects,
              let target = request.url,
              PTLImageDownload.isAllowedImageURL(target)
        else {
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }
}

/// No-cache pipeline: download + downsample, retains nothing. This is
/// the environment default so previews and the bundled environment
/// render real artwork without a disk cache, and the app's fallback
/// if the caches directory cannot be resolved. Prefetch reports
/// failure because nothing is retained to warm.
public actor PTLTransientImagePipeline: PTLImagePipeline {
    private let session: URLSession

    public init(session: URLSession? = nil) {
        self.session = session ?? PTLImageDownload.ephemeralSession()
    }

    public func image(
        forCandidate url: URL,
        bucket: PTLImageDisplayBucket,
        priority: PTLImagePriority
    ) async throws -> UIImage {
        let source = PTLPublishedArtworkRegion.source(for: url)
        let data = try await PTLImageDownload.data(session: session, url: source.url)
        let decoded = await PTLImageDecoder.decode(data, maxPixelSize: bucket.maxPixelSize, region: source.region)
        try Task.checkCancellation()
        guard let decoded else {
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
