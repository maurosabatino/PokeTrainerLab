import Foundation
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

protocol BackgroundImagePrefetching: Sendable {
    func execute(
        sets: [CardSet], language: CardLanguage,
        onProgress: (@Sendable (ImagePrefetchProgress) -> Void)?
    ) async -> ImagePrefetchResult
}

struct ImagePrefetchUseCase: BackgroundImagePrefetching {
    private let cardRepository: CardRepository
    private let imageCache: ImageDiskCache
    private let logger: AppLogger?

    init(cardRepository: CardRepository, imageCache: ImageDiskCache, logger: AppLogger? = nil) {
        self.cardRepository = cardRepository
        self.imageCache = imageCache
        self.logger = logger
    }

    @discardableResult
    func execute(
        sets: [CardSet],
        language _: CardLanguage,
        onProgress: (@Sendable (ImagePrefetchProgress) -> Void)? = nil
    ) async -> ImagePrefetchResult {
        guard let collected = await collectURLs(sets: sets) else {
            return .init(total: 0, completed: 0, failed: 1)
        }
        let allURLs = collected.urls
        let readFailures = collected.readFailures
        guard let pending = await pendingURLs(from: allURLs) else {
            return .init(total: 0, completed: 0, failed: 1)
        }
        let total = pending.count
        guard total > 0 else {
            logger?.info("Image prefetch: all \(allURLs.count) images already cached")
            return .init(total: 0, completed: 0, failed: readFailures)
        }

        logger?.info("Image prefetch: downloading \(total) images (\(allURLs.count - total) already cached)")

        var completed = 0
        var failed = readFailures
        let maxConcurrent = 6

        await withTaskGroup(of: Bool.self) { group in
            var nextIndex = 0

            while nextIndex < min(maxConcurrent, total) {
                let url = pending[nextIndex]
                nextIndex += 1
                group.addTask(priority: .background) {
                    await imageCache.prefetch(url: url)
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
                        await imageCache.prefetch(url: url)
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

    /// `nil` when cancelled mid-collection.
    private func collectURLs(sets: [CardSet]) async -> CollectedURLs? {
        var allURLs: [URL] = []
        var readFailures = 0
        for set in sets {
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

    /// `nil` when cancelled while probing the cache.
    private func pendingURLs(from allURLs: [URL]) async -> [URL]? {
        var pending: [URL] = []
        for url in Set(allURLs) {
            guard !Task.isCancelled else { return nil }
            if await !imageCache.isCached(url: url) {
                pending.append(url)
            }
        }
        return pending
    }
}
