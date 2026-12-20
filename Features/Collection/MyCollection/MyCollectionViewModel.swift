import Foundation
import Observation
import PokeTrainerLabDomain

/// "La mia collezione": every owned card in one artwork-first grid.
///
/// Data path (performance budget): ownership rows first (only what
/// the user owns), then `cardSummaries(variantIDs:)` in batches of
/// 500 for exactly those printings, then cached prices for their IDs. The full catalog is never loaded. Search, filters,
/// grouping and sorting run in memory over the owned entries; the
/// view renders a paginated prefix (`MyCollectionLogic.pageSize`)
/// in a lazy grid/stack.
@Observable
@MainActor
final class MyCollectionViewModel {
    private(set) var entries: [MyCollectionEntry] = []
    private(set) var displayItems: [MyCollectionDisplayItem] = []
    private(set) var visibleCount = MyCollectionLogic.pageSize
    private(set) var isLoading = false
    private(set) var hasLoadedOnce = false
    private(set) var showcase = MyCollectionShowcase()
    private(set) var featuredProgress: MyCollectionShowcase.SetProgress?
    private(set) var nearComplete: [MyCollectionShowcase.SetProgress] = []

    var showsShowcase: Bool {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && filters.activeCount == 0
    }
    private(set) var errorMessage: String?

    var searchText = "" {
        didSet { if searchText != oldValue { scheduleRecompute(debounce: true) } }
    }

    var filters = MyCollectionFilters() {
        didSet { if filters != oldValue { scheduleRecompute() } }
    }

    var grouping: MyCollectionGrouping = .grouped {
        didSet { if grouping != oldValue { scheduleRecompute() } }
    }

    var sort: MyCollectionSort = .dateAdded {
        didSet {
            guard oldValue != sort else { return }
            let direction = sort.defaultAscending
            if ascending == direction {
                scheduleRecompute()
            } else {
                ascending = direction
            }
        }
    }

    var ascending = MyCollectionSort.dateAdded.defaultAscending {
        didSet { if ascending != oldValue { scheduleRecompute() } }
    }

    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository
    private let cardSetRepository: (any CardSetRepository)?
    private let cardPricingRepository: (any CardPricingRepository)?
    private let preferredLanguage: CardLanguage
    private let logger: AppLogger?
    private let priceEvaluator = EvaluatePriceWatchUseCase()

    @ObservationIgnored private var loadGeneration = UUID()
    @ObservationIgnored private var displayTask: Task<Void, Never>?

    init(
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository,
        cardSetRepository: (any CardSetRepository)? = nil,
        cardPricingRepository: (any CardPricingRepository)? = nil,
        preferredLanguage: CardLanguage = .appDefault,
        logger: AppLogger? = nil
    ) {
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.cardSetRepository = cardSetRepository
        self.cardPricingRepository = cardPricingRepository
        self.preferredLanguage = preferredLanguage
        self.logger = logger
    }

    // MARK: - Derived totals (whole collection, unfiltered)
    //
    // Stored, recomputed only when `entries`/`displayItems` change:
    // as computed properties they re-scanned the whole collection on
    // every body pass, including each pagination step while
    // scrolling (slice J).

    private(set) var totalCopies = 0
    var totalPrintings: Int { entries.count }
    private(set) var pricedCopies = 0
    private(set) var estimatedValueEUR = 0.0
    private(set) var filteredCopies = 0

    var visibleItems: ArraySlice<MyCollectionDisplayItem> {
        displayItems.prefix(visibleCount)
    }

    var hasMorePages: Bool { visibleCount < displayItems.count }

    // MARK: - Filter options present in the owned entries

    var availableSets: [(code: String, label: String)] {
        var labels: [String: String] = [:]
        for entry in entries {
            let summary = entry.summary
            labels[summary.setCode] = summary.setAbbreviation.isEmpty
                ? summary.setCode.uppercased() : summary.setAbbreviation
        }
        return labels
            .map { (code: $0.key, label: $0.value) }
            .sorted { $0.label < $1.label }
    }

    var availableRarities: [String] {
        Array(Set(entries.compactMap { $0.summary.rarity?.designation })).sorted()
    }

    var availableCardTypes: [CardType] {
        CardType.allCases.filter { type in
            entries.contains { $0.summary.cardType == type }
        }
    }

    var availableLanguages: [CardLanguage] {
        Array(Set(entries.map { $0.summary.language })).sorted()
    }

    // MARK: - Loading

    func load() async {
        let generation = UUID()
        loadGeneration = generation
        isLoading = entries.isEmpty
        errorMessage = nil
        defer {
            if loadGeneration == generation {
                isLoading = false
            }
        }
        do {
            let ownerships = try await cardOwnershipRepository.ownerships()
                .filter { $0.copiesCount > 0 }
            guard isCurrent(generation) else { return }

            // Batch summary lookup for exactly the owned printings,
            // chunked so a huge collection stays one bounded query
            // per 500 variant IDs (the GRDB implementation chunks
            // again under SQLite's parameter limit).
            let variantIDs = ownerships.map(\.variantID)
            var summaries: [CardSummary] = []
            for offset in stride(from: 0, to: variantIDs.count, by: 500) {
                try Task.checkCancellation()
                let chunk = Array(
                    variantIDs[offset ..< min(offset + 500, variantIDs.count)]
                )
                summaries.append(
                    contentsOf: try await cardRepository.cardSummaries(variantIDs: chunk)
                )
                guard isCurrent(generation) else { return }
            }

            let priceRows = await loadPrices(variantIDs: summaries.map(\.id))
            guard isCurrent(generation) else { return }

            let prepared = try await Self.prepareEntries(
                ownerships: ownerships, summaries: summaries, prices: priceRows,
                preferredLanguage: preferredLanguage
            )
            guard isCurrent(generation) else { return }
            entries = prepared.entries
            showcase = prepared.showcase
            featuredProgress = nil
            nearComplete = []
            totalCopies = prepared.copies
            pricedCopies = prepared.pricedCopies
            estimatedValueEUR = prepared.value
            let task = scheduleRecompute()
            await withTaskCancellationHandler {
                await task.value
            } onCancel: {
                task.cancel()
            }
            guard isCurrent(generation) else { return }
            hasLoadedOnce = true

            // Set metadata is secondary. The owned cards and artwork
            // remain visible even if a catalog language is unavailable.
            let progress = await Self.loadShowcaseProgress(
                showcase: prepared.showcase, repository: cardSetRepository, logger: logger
            )
            guard isCurrent(generation) else { return }
            featuredProgress = progress.featured
            nearComplete = progress.nearComplete
        } catch is CancellationError {
            return
        } catch {
            guard isCurrent(generation) else { return }
            logger?.error("Failed loading my collection: \(error)")
            errorMessage = L10n.MyCollection.loadError
            hasLoadedOnce = true
        }
    }

    private func loadPrices(variantIDs: [String]) async -> [CardPricing] {
        guard let cardPricingRepository, !variantIDs.isEmpty else { return [] }
        let interval = PerformanceSignpost.begin("MyCollectionCachedPrices")
        defer { PerformanceSignpost.end("MyCollectionCachedPrices", interval) }
        do {
            return try await cardPricingRepository.pricing(variantIDs: variantIDs)
        } catch is CancellationError {
            return []
        } catch {
            logger?.warning("My collection pricing load failed: \(error)")
            return []
        }
    }

    private struct PreparedEntries: Sendable {
        let entries: [MyCollectionEntry]
        let copies: Int
        let pricedCopies: Int
        let value: Double
        let showcase: MyCollectionShowcase
    }

    private nonisolated static func prepareEntries(
        ownerships: [CardOwnership], summaries: [CardSummary],
        prices: [CardPricing], preferredLanguage: CardLanguage
    ) async throws -> PreparedEntries {
        let worker = Task.detached(priority: .userInitiated) {
            let interval = PerformanceSignpost.begin("MyCollectionBuild")
            defer { PerformanceSignpost.end("MyCollectionBuild", interval) }
            var pricesByKey: [String: Double] = [:]
            let evaluator = EvaluatePriceWatchUseCase()
            for row in prices {
                try Task.checkCancellation()
                guard let price = evaluator.cachedPriceEUR(pricing: row) else { continue }
                pricesByKey["\(row.variantID)|\(row.language.identifier)"] = price
                pricesByKey[row.variantID] = price
            }
            let entries = MyCollectionLogic.buildEntries(
                ownerships: ownerships, summaries: summaries,
                priceEURByKey: pricesByKey, preferredLanguage: preferredLanguage
            )
            try Task.checkCancellation()
            var copies = 0
            var pricedCopies = 0
            var value = 0.0
            for entry in entries {
                copies += entry.copies
                if let price = entry.priceEUR {
                    pricedCopies += entry.copies
                    value += price * Double(entry.copies)
                }
            }
            return PreparedEntries(
                entries: entries, copies: copies, pricedCopies: pricedCopies, value: value,
                showcase: MyCollectionShowcase(entries: entries)
            )
        }
        return try await withTaskCancellationHandler {
            try await worker.value
        } onCancel: {
            worker.cancel()
        }
    }

    private nonisolated static func loadShowcaseProgress(
        showcase: MyCollectionShowcase, repository: (any CardSetRepository)?, logger: AppLogger?
    ) async -> (featured: MyCollectionShowcase.SetProgress?, nearComplete: [MyCollectionShowcase.SetProgress]) {
        guard let repository else { return (nil, []) }
        var sets: [CardSet] = []
        for language in showcase.languages.sorted() {
            if Task.isCancelled { return (nil, []) }
            do {
                sets.append(contentsOf: try await repository.sets(language: language))
            } catch is CancellationError {
                return (nil, [])
            } catch {
                logger?.warning("Collection showcase set metadata unavailable for \(language.identifier): \(error)")
            }
        }
        return showcase.progress(in: sets)
    }

    private func isCurrent(_ generation: UUID) -> Bool {
        !Task.isCancelled && loadGeneration == generation
    }

    // MARK: - Presentation state

    func resetFilters() {
        filters = MyCollectionFilters()
    }

    func toggleSortDirection() {
        ascending.toggle()
    }

    /// Called when a tile near the end of the visible page appears.
    func loadMoreIfNeeded(currentItemID: String) {
        guard hasMorePages else { return }
        let end = min(visibleCount, displayItems.count)
        let tail = displayItems[max(0, end - 12) ..< end]
        guard tail.contains(where: { $0.id == currentItemID }) else { return }
        visibleCount += MyCollectionLogic.pageSize
    }

    @discardableResult
    private func scheduleRecompute(debounce: Bool = false) -> Task<Void, Never> {
        displayTask?.cancel()
        let (entries, query, filters, grouping, sort, ascending) = (
            entries, searchText, filters, grouping, sort, ascending
        )
        let task = Task { [weak self] in
            do {
                if debounce { try await Task.sleep(for: .milliseconds(150)) }
                try Task.checkCancellation()
                let worker = Task.detached(priority: .userInitiated) {
                    let interval = PerformanceSignpost.begin("MyCollectionFilter")
                    defer { PerformanceSignpost.end("MyCollectionFilter", interval) }
                    let items = try MyCollectionLogic.computeDisplayItems(
                        entries: entries, query: query, filters: filters, grouping: grouping,
                        sort: sort, ascending: ascending, checkCancellation: { try Task.checkCancellation() }
                    )
                    return (items, items.reduce(0) { $0 + $1.totalCopies })
                }
                let (items, copies) = try await withTaskCancellationHandler {
                    try await worker.value
                } onCancel: {
                    worker.cancel()
                }
                guard let self, !Task.isCancelled else { return }
                visibleCount = MyCollectionLogic.pageSize
                displayItems = items
                filteredCopies = copies
            } catch {
                // Both the debounce and the pure worker only throw cancellation.
            }
        }
        displayTask = task
        return task
    }

    /// Await the latest scheduled filter without assuming a debounce duration.
    func waitForDisplayUpdate() async {
        await displayTask?.value
    }

    func cancelDisplayWork() {
        displayTask?.cancel()
    }
}
