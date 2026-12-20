import Foundation
import Observation
import PokeTrainerLabDomain

/// "La mia collezione": every owned card in one artwork-first grid.
///
/// Data path (performance budget): ownership rows first (only what
/// the user owns), then `cardSummaries(variantIDs:)` in batches of
/// 500 for exactly those printings, then cached pricing per distinct
/// owned language. The full catalog is never loaded. Search, filters,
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
    private(set) var errorMessage: String?

    var searchText = "" {
        didSet { recompute() }
    }

    var filters = MyCollectionFilters() {
        didSet { recompute() }
    }

    var grouping: MyCollectionGrouping = .grouped {
        didSet { recompute() }
    }

    var sort: MyCollectionSort = .dateAdded {
        didSet {
            guard oldValue != sort else { return }
            ascending = sort.defaultAscending
            recompute()
        }
    }

    var ascending = MyCollectionSort.dateAdded.defaultAscending {
        didSet { recompute() }
    }

    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository
    private let cardPricingRepository: (any CardPricingRepository)?
    private let preferredLanguage: CardLanguage
    private let logger: AppLogger?
    private let priceEvaluator = EvaluatePriceWatchUseCase()

    @ObservationIgnored private var loadGeneration = UUID()

    init(
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository,
        cardPricingRepository: (any CardPricingRepository)? = nil,
        preferredLanguage: CardLanguage = .appDefault,
        logger: AppLogger? = nil
    ) {
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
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

    var visibleItems: [MyCollectionDisplayItem] {
        MyCollectionLogic.page(items: displayItems, visibleCount: visibleCount)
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

            let prices = await loadPrices(
                languages: Set(summaries.map(\.language))
            )
            guard isCurrent(generation) else { return }

            entries = MyCollectionLogic.buildEntries(
                ownerships: ownerships,
                summaries: summaries,
                priceEURByKey: prices,
                preferredLanguage: preferredLanguage
            )
            hasLoadedOnce = true
            recomputeTotals()
            recompute()
        } catch is CancellationError {
            return
        } catch {
            guard isCurrent(generation) else { return }
            logger?.error("Failed loading my collection: \(error)")
            errorMessage = L10n.MyCollection.loadError
            hasLoadedOnce = true
        }
    }

    /// Cached prices only, one batch read per owned language. A
    /// pricing failure degrades to "no price" instead of failing the
    /// whole screen: artwork and copies are the point here.
    private func loadPrices(
        languages: Set<CardLanguage>
    ) async -> [String: Double] {
        guard let cardPricingRepository else { return [:] }
        var prices: [String: Double] = [:]
        for language in languages.sorted() {
            do {
                let pricing = try await cardPricingRepository.pricing(language: language)
                for entry in pricing {
                    guard let price = priceEvaluator.cachedPriceEUR(pricing: entry) else {
                        continue
                    }
                    prices["\(entry.variantID)|\(entry.language.identifier)"] = price
                    if prices[entry.variantID] == nil {
                        prices[entry.variantID] = price
                    }
                }
            } catch {
                logger?.warning(
                    "My collection pricing load failed for \(language.identifier): \(error)"
                )
            }
        }
        return prices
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
        guard hasMorePages,
              let index = visibleItems.firstIndex(where: { $0.id == currentItemID }),
              index >= visibleItems.count - 12 else { return }
        visibleCount += MyCollectionLogic.pageSize
    }

    private func recomputeTotals() {
        totalCopies = entries.reduce(0) { $0 + $1.copies }
        pricedCopies = entries
            .filter { $0.priceEUR != nil }
            .reduce(0) { $0 + $1.copies }
        estimatedValueEUR = entries.reduce(0) {
            $0 + ($1.priceEUR ?? 0) * Double($1.copies)
        }
    }

    private func recompute() {
        visibleCount = MyCollectionLogic.pageSize
        displayItems = MyCollectionLogic.displayItems(
            entries: entries,
            query: searchText,
            filters: filters,
            grouping: grouping,
            sort: sort,
            ascending: ascending
        )
        filteredCopies = displayItems.reduce(0) { $0 + $1.totalCopies }
    }
}
