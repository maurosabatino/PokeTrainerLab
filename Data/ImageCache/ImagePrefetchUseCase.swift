import Foundation
import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain

struct ImagePrefetchProgress: Equatable, Sendable {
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
        guard let collected = await collectWork(request: request) else {
            return .init(total: 0, completed: 0, failed: 1)
        }
        let work = collected.work
        let readFailures = collected.readFailures
        guard !Task.isCancelled else {
            return .init(total: 0, completed: 0, failed: 1)
        }
        let pending = await pendingWork(from: work)
        let total = pending.count
        guard total > 0 else {
            logger?.info("Image prefetch: all \(work.count) images already cached")
            return .init(total: 0, completed: 0, failed: readFailures)
        }

        logger?.info("Image prefetch: downloading \(total) images (\(work.count - total) already cached)")

        var completed = 0
        var failed = readFailures
        let maxConcurrent = request.maxConcurrent

        await withTaskGroup(of: Bool.self) { group in
            var nextIndex = 0

            while nextIndex < min(maxConcurrent, total) {
                let item = pending[nextIndex]
                nextIndex += 1
                group.addTask(priority: .background) {
                    await pipeline.prefetch(.prefetch(candidates: item.candidates))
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
                    let item = pending[nextIndex]
                    nextIndex += 1
                    group.addTask(priority: .background) {
                        await pipeline.prefetch(.prefetch(candidates: item.candidates))
                    }
                }
            }
        }

        logger?.info("Image prefetch: completed \(completed)/\(total), failed: \(failed)")
        return .init(total: total, completed: completed, failed: failed)
    }

    /// One unit of prefetch work: the candidate chain that satisfies
    /// it. Card artwork is a single-candidate chain; set branding is
    /// the set's whole fallback chain (localised logo -> English
    /// logo -> symbol -> parent set) as one unit, so prefetch stops
    /// at the first reachable candidate exactly like the UI does and
    /// the pipeline remembers that winner, instead of downloading
    /// (and 404-ing) up to a dozen candidates per set on every pass
    /// (performance audit 2026-12-19). A chain therefore counts once
    /// in progress/results, and fails only when no candidate loads —
    /// a dead localised logo is no longer a reported failure when
    /// the English one is on disk.
    private struct PrefetchWork: Sendable {
        let candidates: [URL]
    }

    private struct CollectedWork {
        let work: [PrefetchWork]
        let readFailures: Int
    }

    /// `nil` when cancelled mid-collection. Branding chains come from
    /// the set model itself; card artwork requires reading persisted
    /// cards. Sets with no branding candidates contribute no work.
    private func collectWork(request: ImagePrefetchRequest) async -> CollectedWork? {
        var work: [PrefetchWork] = []
        var readFailures = 0
        for set in request.sets {
            if request.kind == .setBranding {
                let candidates = ImageDownloadPolicy.brandingURLs(for: set)
                if !candidates.isEmpty {
                    work.append(PrefetchWork(candidates: candidates))
                }
                continue
            }
            guard !Task.isCancelled else { return nil }
            do {
                let cards = try await cardRepository.cards(set: set)
                work.append(contentsOf: cards.compactMap(\.images.front).map {
                    PrefetchWork(candidates: [$0])
                })
            } catch {
                readFailures += 1
                logger?.warning("Image prefetch could not read \(set.code): \(error)")
            }
        }
        return CollectedWork(work: work, readFailures: readFailures)
    }

    /// Deduplicated by exact chain in first-seen order (set order is
    /// nondeterministic, so a resumed prefetch used to restart from a
    /// random point in the catalog), then probed against the pipeline
    /// in one batch hop. A chain with any candidate already on disk
    /// is satisfied — the displayable asset exists, and the
    /// remembered winner (when there is one) points the UI at it —
    /// so only chains with nothing cached are pending.
    private func pendingWork(from work: [PrefetchWork]) async -> [PrefetchWork] {
        var seen: Set<[URL]> = []
        let unique = work.filter { seen.insert($0.candidates).inserted }
        let allCandidates = unique.flatMap(\.candidates)
        let cached = await pipeline.cachedURLs(among: allCandidates)
        return unique.filter { item in
            item.candidates.allSatisfy { !cached.contains($0) }
        }
    }
}
