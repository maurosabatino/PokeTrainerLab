import Foundation
import PokeTrainerLabDomain

struct ImagePrefetchProgress {
    let total: Int
    let completed: Int

    var fraction: Double {
        guard total > 0 else { return 0 }
        return Double(completed) / Double(total)
    }
}

struct ImagePrefetchUseCase {
    private let cardRepository: CardRepository
    private let imageCache: ImageDiskCache
    private let logger: AppLogger?

    init(cardRepository: CardRepository, imageCache: ImageDiskCache, logger: AppLogger? = nil) {
        self.cardRepository = cardRepository
        self.imageCache = imageCache
        self.logger = logger
    }

    func execute(
        sets: [CardSet],
        language _: CardLanguage,
        onProgress: ((ImagePrefetchProgress) -> Void)? = nil
    ) async {
        var allURLs: [URL] = []
        for set in sets {
            guard !Task.isCancelled else { return }
            let cards = await (try? cardRepository.cards(set: set)) ?? []
            allURLs.append(contentsOf: cards.compactMap(\.images.front))
        }

        var pending: [URL] = []
        for url in allURLs {
            if await !imageCache.isCached(url: url) { pending.append(url) } // swiftlint:disable:this for_where
        }
        let total = pending.count
        guard total > 0 else {
            logger?.info("Image prefetch: all \(allURLs.count) images already cached")
            return
        }

        logger?.info("Image prefetch: downloading \(total) images (\(allURLs.count - total) already cached)")

        var completed = 0
        var failed = 0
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
                completed += 1
                if !success { failed += 1 }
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
    }
}
