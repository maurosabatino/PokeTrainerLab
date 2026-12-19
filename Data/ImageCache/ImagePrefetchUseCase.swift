import Foundation
import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain

struct ImagePrefetchProgress: Sendable {
    let total: Int
    let completed: Int

    var fraction: Double {
        guard total > 0 else { return 0 }
        return Double(completed) / Double(total)
    }
}

struct ImagePrefetchResult: Sendable {
    let total: Int
    let completed: Int
    let failed: Int
    var succeeded: Bool {
        total == completed && failed == 0
    }
}

/// Typed prefetch scope: set branding (logo/symbol, bulk-safe) is never
/// mixed with card artwork (open set or explicit per-set opt-in only).
struct ImagePrefetchRequest: Sendable {
    enum Kind: Sendable, Equatable {
        case setBranding
        case cardImages
    }

    let sets: [CardSet]
    let kind: Kind
    let maxConcurrent: Int

    init(sets: [CardSet], kind: Kind, maxConcurrent: Int = 6) {
        self.sets = sets
        self.kind = kind
        self.maxConcurrent = min(8, max(1, maxConcurrent))
    }
}

protocol BackgroundImagePrefetching: Sendable {
    func execute(
        request: ImagePrefetchRequest, language: CardLanguage,
        onProgress: (@Sendable (ImagePrefetchProgress) -> Void)?
    ) async -> ImagePrefetchResult
}

struct ImagePrefetchUseCase: BackgroundImagePrefetching {
    private let cardRepository: CardRepository
    /// The shared image pipeline; this use case only decides *which*
    /// URLs bulk work may warm (`ImageDownloadPolicy`) and in what
    /// order — downloading, coalescing and disk accounting are the
    /// pipeline's.
    private let pipeline: any PTLImagePipeline
    private let logger: AppLogger?

    init(cardRepository: CardRepository, pipeline: any PTLImagePipeline, logger: AppLogger? = nil) {
        self.cardRepository = cardRepository
        self.pipeline = pipeline
        self.logger = logger
    }

    @discardableResult
    func execute(
        request: ImagePrefetchRequest,
        language _: CardLanguage,
        onProgress: (@Sendable (ImagePrefetchProgress) -> Void)? = nil
    ) async -> ImagePrefetchResult {
        let state = PerformanceSignpost.begin("ImagePrefetch")
        defer { PerformanceSignpost.end("ImagePrefetch", state) }
        guard let collected = await collectURLs(request: request) else {
            return .init(total: 0, completed: 0, failed: 1)
        }
        let allURLs = collected.urls
        let readFailures = collected.readFailures
        guard !Task.isCancelled else {
            return .init(total: 0, completed: 0, failed: 1)
        }
        let pending = await pendingURLs(from: allURLs)
        let total = pending.count
        guard total > 0 else {
            logger?.info("Image prefetch: all \(allURLs.count) images already cached")
            return .init(total: 0, completed: 0, failed: readFailures)
        }

        logger?.info("Image prefetch: downloading \(total) images (\(allURLs.count - total) already cached)")

        var completed = 0
        var failed = readFailures
        let maxConcurrent = request.maxConcurrent

        await withTaskGroup(of: Bool.self) { group in
            var nextIndex = 0

            while nextIndex < min(maxConcurrent, total) {
                let url = pending[nextIndex]
                nextIndex += 1
                group.addTask(priority: .background) {
                    await pipeline.prefetch(.prefetch(url: url))
                }
            }

            for await success in group {
                if Task.isCancelled {
                    group.cancelAll()
                    break
                }
                completed += 1
                if !success {
                    failed += 1
                }
                onProgress?(ImagePrefetchProgress(total: total, completed: completed))

                if nextIndex < total {
                    let url = pending[nextIndex]
                    nextIndex += 1
                    group.addTask(priority: .background) {
                        await pipeline.prefetch(.prefetch(url: url))
                    }
                }
            }
        }

        logger?.info("Image prefetch: completed \(completed)/\(total), failed: \(failed)")
        return .init(total: total, completed: completed, failed: failed)
    }

    private struct CollectedURLs {
        let urls: [URL]
        let readFailures: Int
    }

    /// `nil` when cancelled mid-collection. Branding URLs come from the
    /// set model itself; card artwork requires reading persisted cards.
    private func collectURLs(request: ImagePrefetchRequest) async -> CollectedURLs? {
        var allURLs: [URL] = []
        var readFailures = 0
        for set in request.sets {
            if request.kind == .setBranding {
                allURLs.append(contentsOf: ImageDownloadPolicy.brandingURLs(for: set))
                continue
            }
            guard !Task.isCancelled else { return nil }
            do {
                let cards = try await cardRepository.cards(set: set)
                allURLs.append(contentsOf: cards.compactMap(\.images.front))
            } catch {
                readFailures += 1
                logger?.warning("Image prefetch could not read \(set.code): \(error)")
            }
        }
        return CollectedURLs(urls: allURLs, readFailures: readFailures)
    }

    /// Deduplicated in first-seen order (set order is nondeterministic, so
    /// a resumed prefetch used to restart from a random point in the
    /// catalog), probed against the pipeline in one batch hop. Each URL
    /// is then prefetched as its own single-candidate request, so a
    /// branding chain is warmed in full, not just its first reachable
    /// candidate.
    private func pendingURLs(from allURLs: [URL]) async -> [URL] {
        var seen: Set<URL> = []
        let unique = allURLs.filter { seen.insert($0).inserted }
        let cached = await pipeline.cachedURLs(among: unique)
        return unique.filter { !cached.contains($0) }
    }
}
