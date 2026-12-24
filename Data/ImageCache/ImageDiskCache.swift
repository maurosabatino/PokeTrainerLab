import CryptoKit
import PokeTrainerLabData
import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import UIKit

/// Disk-backed image service owned by AppDependencyContainer. One actor
/// coalesces downloads, retains original bytes and per-bucket bitmaps,
/// and owns cache accounting. It shares the global DownloadConcurrencyGate
/// with catalog sync, so visible cells can promote queued prefetch work.
actor ImagePipeline: PTLImagePipeline {
    /// Default on-disk cap: 512 MiB. Card artwork for a full offline
    /// catalog (possibly several languages) can otherwise grow to
    /// gigabytes with no bound (assessment 2026-12-15, §2.6).
    static let defaultMaxDiskBytes: Int64 = 512 * 1024 * 1024

    let directory: URL
    let maxDiskBytes: Int64

    private let session: URLSession
    private let liveBundles = TCGLiveBundleService()
    /// Decoded bitmaps keyed by URL + display bucket
    /// (`PTLImageDisplayBucket.cacheKey(for:)`): a thumbnail decode
    /// never serves a detail surface, and a fullscreen decode is never
    /// kept alive by grid cells. The disk file stays keyed by URL
    /// alone — original bytes are shared by every bucket.
    private let memoryCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 48 * 1024 * 1024
        cache.countLimit = 240
        return cache
    }()

    /// Rebuilt once from file metadata, then maintained by this actor.
    /// Evicting a file no longer scans or sorts the whole directory.
    private var diskIndex: DiskLRU?

    /// Downloads already running, by URL. Grid cells and the prefetcher
    /// routinely ask for the same artwork at the same time; without
    /// coalescing each caller started its own download of the same
    /// bytes. Waiters are refcounted (performance audit 2026-12-19):
    /// one caller cancelling (a cell scrolling away) only drops its
    /// reference, and the download itself is cancelled when the last
    /// waiter leaves, so fast scrolling no longer downloads every cell
    /// it touches in competition with the visible ones. The download
    /// moves bytes only; each waiter decodes its own bucket.
    private struct InFlightDownload {
        let id: UUID
        let ticket: DownloadConcurrencyGate.Ticket
        let task: Task<Data, Error>
        var waiters: Int
    }

    private var inFlight: [URL: InFlightDownload] = [:]
    /// Short-lived, bounded misses shared by visible cells and prefetch.
    /// Only actual HTTP 404/410 responses qualify, never outages or cancellation.
    private var missingSources = ImageMissingSourceCache()

    /// Shared with the sync data source by the composition root; a
    /// private default keeps previews/tests self-contained.
    private let gate: DownloadConcurrencyGate

    /// Which candidate won each fallback chain last time (set
    /// branding above all), persisted across launches so the dead
    /// prefix of a chain is not re-requested by every cell and
    /// prefetch pass. Injected for tests; production uses the
    /// standard-defaults store.
    private let winnerStore: ImageChainWinnerStore

    init(
        directory: URL,
        maxDiskBytes: Int64 = ImagePipeline.defaultMaxDiskBytes,
        winnerStore: ImageChainWinnerStore = ImageChainWinnerStore(),
        gate: DownloadConcurrencyGate = DownloadConcurrencyGate(),
        session: URLSession = PTLImageDownload.ephemeralSession()
    ) {
        self.directory = directory
        self.maxDiskBytes = maxDiskBytes
        self.winnerStore = winnerStore
        self.gate = gate
        self.session = session
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func image(
        forCandidate url: URL,
        bucket: PTLImageDisplayBucket,
        priority: PTLImagePriority
    ) async throws -> UIImage {
        if let image = memoryCache.object(forKey: bucket.cacheKey(for: url) as NSString) {
            return image
        }
        let source = PTLPublishedArtworkRegion.source(for: url)
        let file = cacheFile(for: source.url)
        if let image = await Self.decodeFromDisk(
            file, maxPixelSize: bucket.maxPixelSize, priority: priority, region: source.region
        ) {
            // Disk read counts as use for LRU ordering. Memory hits do
            // not touch the file: grid scrolling would otherwise turn
            // into a stream of metadata writes on this actor.
            touch(file)
            remember(image, for: url, bucket: bucket)
            return image
        }
        try Task.checkCancellation()
        let data = try await downloadBytes(for: source.url, file: file, priority: priority)
        guard let image = await Self.decode(
            data, maxPixelSize: bucket.maxPixelSize, priority: priority, region: source.region
        ) else {
            try Task.checkCancellation()
            // Header-valid bytes that do not decode would poison the
            // disk cache: drop the file so the next attempt retries
            // the download instead of failing on the same bytes.
            if deleteFile(file) { diskIndex?.remove(file) }
            throw PTLImagePipelineError.invalidImageData
        }
        remember(image, for: url, bucket: bucket)
        return image
    }

    /// Coalesced, refcounted download of the original bytes, stored to
    /// disk before any waiter resumes. Cancelling a waiter releases
    /// its reference; the underlying download is cancelled only when
    /// the last waiter leaves (cell scrolled away, prefetch stopped).
    private func downloadBytes(for url: URL, file: URL, priority: PTLImagePriority) async throws -> Data {
        try Task.checkCancellation()
        guard !missingSources.contains(url) else { throw PTLImagePipelineError.notFound }
        let entry: InFlightDownload
        if var running = inFlight[url] {
            running.waiters += 1
            inFlight[url] = running
            entry = running
            // A visible cell joining a download a prefetcher queued
            // behind background work promotes it in the gate queue;
            // the shared bytes then arrive at visible priority.
            if priority == .visible {
                await gate.promote(ticket: entry.ticket, to: .interactive)
            }
        } else {
            let ticket = DownloadConcurrencyGate.Ticket()
            let task = Task(priority: priority.taskPriority) {
                try await downloadAndStore(url: url, file: file, priority: priority, ticket: ticket)
            }
            entry = InFlightDownload(id: UUID(), ticket: ticket, task: task, waiters: 1)
            inFlight[url] = entry
        }
        // Exactly one of the cancellation handler and the completion
        // path releases this waiter's reference.
        let release = WaiterRelease()
        do {
            let data = try await withTaskCancellationHandler {
                try await entry.task.value
            } onCancel: {
                if release.claim() {
                    Task { await self.releaseWaiter(for: url, id: entry.id, cancelIfLast: true) }
                }
            }
            if release.claim() {
                releaseWaiter(for: url, id: entry.id, cancelIfLast: false)
            }
            // Awaiting the shared task does not throw when only this
            // waiter was cancelled; surface it so the caller does not
            // decode pixels nobody is waiting for anymore.
            try Task.checkCancellation()
            return data
        } catch {
            if release.claim() {
                releaseWaiter(for: url, id: entry.id, cancelIfLast: false)
            }
            throw error
        }
    }

    private func releaseWaiter(for url: URL, id: UUID, cancelIfLast: Bool) {
        guard var entry = inFlight[url], entry.id == id else { return }
        entry.waiters -= 1
        if entry.waiters <= 0 {
            inFlight[url] = nil
            if cancelIfLast {
                entry.task.cancel()
            }
        } else {
            inFlight[url] = entry
        }
    }

    /// One coalesced download under the global gate. Release the network
    /// permit after fetch + validation, before touching the disk index. Cancelling the last waiter cancels this
    /// task; a still-queued waiter is removed from the gate and never
    /// reaches the session.
    private func downloadAndStore(
        url: URL,
        file: URL,
        priority: PTLImagePriority,
        ticket: DownloadConcurrencyGate.Ticket
    ) async throws -> Data {
        let state = PerformanceSignpost.begin("ImageDownload")
        defer { PerformanceSignpost.end("ImageDownload", state) }
        try await gate.acquire(ticket: ticket, priority: priority.gatePriority)
        let data: Data
        do {
            // Streamed, 12 MB per-file cap, HTTPS-only redirects: an
            // oversized/hostile body is aborted mid-download and
            // never reaches disk.
            let bytes = TCGLiveMaterialArtwork.isReference(url)
                ? try await liveBundles.imageData(for: url)
                : try await PTLImageDownload.data(session: session, url: url)
            guard PTLImageDecoder.isDecodableImage(bytes) else {
                throw PTLImagePipelineError.invalidImageData
            }
            data = bytes
        } catch {
            if !Task.isCancelled, (error as? PTLImagePipelineError) == .notFound {
                missingSources.insert(url)
            }
            await gate.release()
            throw error
        }
        await gate.release()
        try Task.checkCancellation()
        // File contents and accounting change in one actor turn so two
        // downloads cannot evict each other's as-yet unaccounted writes.
        try data.write(to: file, options: .atomic)
        if diskIndex == nil { rebuildDiskIndex() }
        diskIndex?.insert(file, size: Int64(data.count))
        pruneToCap(protecting: file)
        return data
    }

    /// Disk-only prefetch: download, validate the image header, write.
    /// No full decode and no memory-cache insertion, so background
    /// prefetch never evicts visible cells or burns CPU on pixels
    /// nobody is looking at yet (performance audit 2026-12-19). Joins
    /// the refcounted download, so it coalesces with a visible cell
    /// asking for the same URL and stops when its own task is
    /// cancelled and nobody else is waiting.
    func prefetchCandidate(_ url: URL, priority: PTLImagePriority) async -> Bool {
        let source = PTLPublishedArtworkRegion.source(for: url).url
        let file = cacheFile(for: source)
        // An over-cap file (written before the cap existed, or by a
        // corrupted cache) is not "warmed": re-download under the cap.
        if let size = Self.fileSize(of: file),
           size <= Int64(PTLImageDecoder.maximumDownloadBytes) {
            return true
        }
        do {
            _ = try await downloadBytes(for: source, file: file, priority: priority)
            return true
        } catch {
            return false
        }
    }

    func isCached(url: URL) -> Bool {
        let source = PTLPublishedArtworkRegion.source(for: url).url
        return FileManager.default.fileExists(atPath: cacheFile(for: source).path)
    }

    /// Batch probe in one actor hop. The prefetcher checks thousands of
    /// URLs before a bulk download; one `isCached` await per URL serialised
    /// that check behind every other cache operation.
    func cachedURLs(among urls: [URL]) -> Set<URL> {
        Set(urls.filter { isCached(url: $0) })
    }

    /// Total occupancy for Settings/Profile. Scans the directory;
    /// call it when showing the value, not per image.
    func usage() -> PTLImageCacheUsage {
        // iOS may purge Caches files outside this actor; Settings accounting
        // reflects disk reality and refreshes the index at the same time.
        rebuildDiskIndex()
        return PTLImageCacheUsage(
            totalBytes: diskIndex?.totalBytes ?? 0,
            fileCount: diskIndex?.count ?? 0
        )
    }

    /// Bytes occupied by the given URLs when cached (deduplicated).
    /// Lets Settings split set logos/symbols from card artwork even
    /// though cache files are hash-named with no category metadata.
    func usageBytes(for urls: [URL]) -> Int64 {
        var seen: Set<URL> = []
        var total: Int64 = 0
        for url in urls {
            let source = PTLPublishedArtworkRegion.source(for: url).url
            guard seen.insert(source).inserted else { continue }
            let values = try? cacheFile(for: source).resourceValues(forKeys: [.fileSizeKey])
            total += Int64(values?.fileSize ?? 0)
        }
        return total
    }

    /// Evicts least-recently-used files until the cache is within
    /// `maxDiskBytes`. Runs automatically after writes that cross the
    /// cap; call explicitly to shrink a pre-existing over-cap cache
    /// (e.g. once at launch) without waiting for the next download.
    func enforceDiskCap() {
        rebuildDiskIndex()
        pruneToCap(protecting: nil)
    }

    // MARK: - Chain-winner memory

    func rememberedWinner(for candidates: [URL]) -> URL? {
        winnerStore.winner(for: candidates)
    }

    func rememberWinner(_ winner: URL, for candidates: [URL]) {
        winnerStore.remember(winner, for: candidates)
    }

    func forgetWinner(for candidates: [URL]) {
        winnerStore.forget(for: candidates)
    }

    func clearCache() async throws {
        for entry in inFlight.values { entry.task.cancel() }
        inFlight.removeAll()
        memoryCache.removeAllObjects()
        missingSources = ImageMissingSourceCache()
        // Winners describe bytes that may no longer be on disk and
        // assets that may have appeared since: a cleared cache
        // re-walks every chain in declared order.
        winnerStore.clearAll()
        let files = try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil
        )
        for file in files {
            try? FileManager.default.removeItem(at: file)
        }
        diskIndex = nil
        await liveBundles.clear()
    }

    // MARK: - Disk cap (LRU)

    private func pruneToCap(protecting protectedFile: URL?) {
        guard (diskIndex?.totalBytes ?? 0) > maxDiskBytes else { return }
        let interval = PerformanceSignpost.begin("ImageCache.Eviction")
        defer { PerformanceSignpost.end("ImageCache.Eviction", interval) }
        var candidate = diskIndex?.oldest
        while let file = candidate, (diskIndex?.totalBytes ?? 0) > maxDiskBytes {
            candidate = diskIndex?.newer(than: file)
            // Keep a single just-written image even if it exceeds the
            // cap, matching the existing cache-policy exception.
            if file != protectedFile, deleteFile(file) {
                diskIndex?.remove(file)
            }
        }
    }

    private func deleteFile(_ file: URL) -> Bool {
        do {
            try FileManager.default.removeItem(at: file)
            return true
        } catch {
            // iOS may have removed it itself. Do not retain phantom bytes.
            return !FileManager.default.fileExists(atPath: file.path)
        }
    }

    private struct IndexedFile {
        let url: URL
        let size: Int64
        let modifiedAt: Date
    }

    private func rebuildDiskIndex() {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles
        )) ?? []
        let files = urls.compactMap { url -> IndexedFile? in
            guard let values = try? url.resourceValues(forKeys: keys),
                  values.isRegularFile == true, let size = values.fileSize else { return nil }
            return IndexedFile(url: url, size: Int64(size), modifiedAt: values.contentModificationDate ?? .distantPast)
        }
        var index = DiskLRU()
        for file in files.sorted(by: { $0.modifiedAt < $1.modifiedAt }) {
            // Drop enumeration's cached resource values so these index keys
            // do not also retain filesystem metadata.
            let url = URL(fileURLWithPath: file.url.path, isDirectory: false)
            index.insert(url, size: file.size)
        }
        diskIndex = index
    }

    /// Marks a file as recently used by refreshing its modification
    /// date, which is the LRU ordering key. Reading size/timestamps of
    /// files inside the app container is declared in
    /// Resources/PrivacyInfo.xcprivacy (reason C617.1).
    private func touch(_ file: URL) {
        if (try? FileManager.default.setAttributes(
            [.modificationDate: Date()], ofItemAtPath: file.path
        )) != nil {
            diskIndex?.touch(file)
        }
    }

    /// Disk read + decode off this actor, so a visible cell never queues
    /// behind a background decode (performance audit 2026-12-19).
    private nonisolated static func decodeFromDisk(
        _ file: URL,
        maxPixelSize: Int,
        priority: PTLImagePriority,
        region: PTLPublishedArtworkRegion?
    ) async -> UIImage? {
        let data = await Task.detached(priority: priority.taskPriority) { () -> Data? in
            guard let size = fileSize(of: file),
                  size <= Int64(PTLImageDecoder.maximumDownloadBytes) else { return nil }
            return try? Data(contentsOf: file)
        }.value
        guard let data, !Task.isCancelled else { return nil }
        return await PTLImageDecoder.decode(data, maxPixelSize: maxPixelSize, region: region)
    }

    /// Decode of freshly downloaded bytes, off this actor like the
    /// disk path, bounded to the waiter's display bucket.
    private nonisolated static func decode(
        _ data: Data,
        maxPixelSize: Int,
        priority: PTLImagePriority,
        region: PTLPublishedArtworkRegion?
    ) async -> UIImage? {
        await PTLImageDecoder.decode(data, maxPixelSize: maxPixelSize, region: region)
    }

    private nonisolated static func fileSize(of file: URL) -> Int64? {
        let values = try? file.resourceValues(forKeys: [.fileSizeKey])
        return values?.fileSize.map(Int64.init)
    }

    private func remember(_ image: UIImage, for url: URL, bucket: PTLImageDisplayBucket) {
        let cost = image.cgImage.map { $0.bytesPerRow * $0.height } ?? 0
        memoryCache.setObject(image, forKey: bucket.cacheKey(for: url) as NSString, cost: cost)
    }

    private nonisolated func cacheFile(for url: URL) -> URL {
        let hash = SHA256.hash(data: Data(url.absoluteString.utf8))
        let name = hash.compactMap { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(name)
    }
}

/// A doubly-linked LRU backed by keyed nodes. Space is proportional to
/// current files (repeated touches do not accumulate stale heap entries).
private struct DiskLRU {
    private struct Node {
        let size: Int64
        var older: URL?
        var newer: URL?
    }

    private var nodes: [URL: Node] = [:]
    private var newest: URL?
    private(set) var oldest: URL?
    private(set) var totalBytes: Int64 = 0
    var count: Int { nodes.count }

    func newer(than file: URL) -> URL? { nodes[file]?.newer }

    mutating func insert(_ file: URL, size: Int64) {
        remove(file)
        nodes[file] = Node(size: size, older: newest)
        if let newest {
            nodes[newest]?.newer = file
        } else {
            oldest = file
        }
        newest = file
        totalBytes += size
    }

    mutating func touch(_ file: URL) {
        guard file != newest, let size = nodes[file]?.size else { return }
        insert(file, size: size)
    }

    mutating func remove(_ file: URL) {
        guard let node = nodes.removeValue(forKey: file) else { return }
        if let older = node.older {
            nodes[older]?.newer = node.newer
        } else {
            oldest = node.newer
        }
        if let newer = node.newer {
            nodes[newer]?.older = node.older
        } else {
            newest = node.older
        }
        totalBytes -= node.size
    }
}

private extension PTLImagePriority {
    /// Visible work is granted ahead of sync details, which run ahead
    /// of background warming (prefetch / offline / branding).
    var gatePriority: DownloadConcurrencyGate.Priority {
        switch self {
        case .visible: .interactive
        case .prefetch: .background
        }
    }
}

/// Exactly-once token for releasing one download waiter: whichever of
/// the cancellation handler and the completion path claims it first
/// performs the release, the other becomes a no-op.
private final class WaiterRelease: @unchecked Sendable {
    private let lock = NSLock()
    private var claimed = false

    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if claimed { return false }
        claimed = true
        return true
    }
}

/// Small in-memory negative cache; misses are never persisted or counted as
/// cached artwork. The provider may publish the image later, so retry after
/// a short TTL or an explicit cache reset. Monotonic time avoids wall-clock jumps.
struct ImageMissingSourceCache {
    private var expiration: [URL: ContinuousClock.Instant] = [:]
    private let ttl: Duration
    private let capacity: Int

    init(ttl: Duration = .seconds(300), capacity: Int = 512) {
        self.ttl = ttl
        self.capacity = max(1, capacity)
    }

    mutating func contains(_ url: URL, now: ContinuousClock.Instant = .now) -> Bool {
        guard let deadline = expiration[url] else { return false }
        guard deadline > now else {
            expiration.removeValue(forKey: url)
            return false
        }
        return true
    }

    mutating func insert(_ url: URL, now: ContinuousClock.Instant = .now) {
        if expiration[url] == nil, expiration.count >= capacity,
           let oldest = expiration.min(by: { $0.value < $1.value })?.key {
            expiration.removeValue(forKey: oldest)
        }
        expiration[url] = now.advanced(by: ttl)
    }
}
