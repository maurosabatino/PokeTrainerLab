import Foundation
import Observation
import PokeTrainerLabDomain

enum CollectionSortMode: CaseIterable {
    case releaseDate
    case name

    var label: String {
        switch self {
        case .releaseDate: L10n.Collection.Sort.releaseDate
        case .name: L10n.Collection.Sort.name
        }
    }
}

@Observable
@MainActor
final class CollectionViewModel {
    private(set) var groupedSummaries: [(Series, [CollectionSetSummary])] = []
    private(set) var filteredGroupedSummaries: [(Series, [CollectionSetSummary])] = []
    private(set) var isLoading = false
    private(set) var isPreloadingMetadata = false
    private(set) var metadataLoadedCount = 0
    private(set) var metadataFailuresCount = 0
    private(set) var errorMessage: String?

    var searchText = "" {
        didSet { applyFilters() }
    }

    var sortMode: CollectionSortMode = .releaseDate {
        didSet { applyFilters() }
    }

    private let cardRepository: CardRepository
    private let cardSetRepository: CardSetRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let preloadExpansionMetadataUseCase: PreloadExpansionMetadataUseCase?
    private let language: CardLanguage
    private let logger: AppLogger?

    private var seriesWithSets: [(Series, [CardSet])] = []
    /// Normalised name/abbreviation/code per set, folded once at load.
    /// applyFilters runs on every keystroke and on every metadata/ownership
    /// arrival; re-folding three strings per set each time was pure waste.
    private var searchTextBySetID: [CardSet.ID: String] = [:]
    private var metadataBySetID: [CardSet.ID: ExpansionComputedMetadata] = [:]
    private var ownershipBySetID: [CardSet.ID: ExpansionOwnershipSummary] = [:]
    @ObservationIgnored private nonisolated(unsafe) var preloadTask: Task<Void, Never>?
    @ObservationIgnored private nonisolated(unsafe) var ownershipTask: Task<Void, Never>?
    @ObservationIgnored private var summaryRefreshTask: Task<Void, Never>?

    init(
        cardRepository: CardRepository,
        cardSetRepository: CardSetRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        preloadExpansionMetadataUseCase: PreloadExpansionMetadataUseCase? = nil,
        language: CardLanguage = CardLanguage.appDefault,
        logger: AppLogger? = nil
    ) {
        self.cardRepository = cardRepository
        self.cardSetRepository = cardSetRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.preloadExpansionMetadataUseCase = preloadExpansionMetadataUseCase
        self.language = language
        self.logger = logger
    }

    deinit {
        preloadTask?.cancel()
        ownershipTask?.cancel()
    }

    func load() async {
        preloadTask?.cancel()
        ownershipTask?.cancel()

        isLoading = true
        isPreloadingMetadata = false
        metadataLoadedCount = 0
        metadataFailuresCount = 0
        errorMessage = nil
        ownershipBySetID = [:]

        do {
            // Unified catalogs: Japanese sets sit beside the
            // international ones (badge in UI), no mode switch.
            var loaded = try await cardSetRepository.setsBySeries(language: language)
            if language != .japanese,
               let japanese = try? await cardSetRepository.setsBySeries(language: .japanese) {
                loaded += japanese
            }
            seriesWithSets = loaded
            searchTextBySetID = Dictionary(
                loaded.flatMap(\.1).map { cardSet in
                    (cardSet.id, [cardSet.name, cardSet.abbreviation, cardSet.code]
                        .map(\.normalizedForSearch).joined(separator: " "))
                },
                uniquingKeysWith: { first, _ in first }
            )
            let allSets = loaded.flatMap(\.1)
            groupedSummaries = makeGroupedSummaries(from: loaded)
            applyFilters()
            startMetadataPreload(for: allSets)
        } catch {
            logger?.error("Failed loading collection sets: \(error)")
            seriesWithSets = []
            groupedSummaries = []
            filteredGroupedSummaries = []
            errorMessage = L10n.Collection.loadError
        }

        isLoading = false
    }

    var totalSetsCount: Int {
        groupedSummaries.reduce(0) { $0 + $1.1.count }
    }

    var filteredSetsCount: Int {
        filteredGroupedSummaries.reduce(0) { $0 + $1.1.count }
    }

    /// Coalesces summary rebuilds during metadata/ownership preload:
    /// hundreds of sets arrive one by one and rebuilding + sorting the
    /// whole list per arrival is O(n^2) on the MainActor (audit
    /// 2026-12-19). Publishes at most every 250 ms; callers flush at
    /// the end so the final state is never delayed.
    private func scheduleSummaryRefresh() {
        guard summaryRefreshTask == nil else { return }
        summaryRefreshTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard let self, !Task.isCancelled else { return }
            summaryRefreshTask = nil
            groupedSummaries = makeGroupedSummaries(from: seriesWithSets)
            applyFilters()
        }
    }

    private func flushSummaryRefresh() {
        summaryRefreshTask?.cancel()
        summaryRefreshTask = nil
        groupedSummaries = makeGroupedSummaries(from: seriesWithSets)
        applyFilters()
    }

    private func startMetadataPreload(for sets: [CardSet]) {
        guard let preloadExpansionMetadataUseCase else {
            startOwnershipTask(for: sets)
            return
        }

        isPreloadingMetadata = true

        preloadTask = Task { [weak self] in
            guard let self else { return }

            let result = await preloadExpansionMetadataUseCase.execute(
                sets: sets
            ) { [weak self] metadata in
                await MainActor.run { self?.upsertMetadata(metadata) }
            }

            metadataFailuresCount = result.failures.count
            isPreloadingMetadata = false
            flushSummaryRefresh()

            if !result.failures.isEmpty {
                logger?.warning("Expansion metadata preload completed with \(result.failures.count) failures")
            }

            startOwnershipTask(for: sets)
        }
    }

    private func startOwnershipTask(for sets: [CardSet]) {
        guard let cardOwnershipRepository else { return }

        ownershipTask = Task { [weak self] in
            guard let self else { return }

            do {
                let ownerships = try await cardOwnershipRepository.ownerships()
                let localMeta = metadataBySetID
                let localRepo = cardRepository
                let localLogger = logger

                // Bounded concurrency: one task per set meant hundreds of
                // simultaneous GRDB reads competing for the pool. A sliding
                // window of 4 keeps the database fed without flooding it;
                // results still land progressively.
                let pending = sets.compactMap { set -> (CardSet, ExpansionComputedMetadata)? in
                    localMeta[set.id].map { (set, $0) }
                }
                await withTaskGroup(of: (CardSet.ID, ExpansionOwnershipSummary?).self) { group in
                    var nextIndex = 0
                    func enqueueNext(group: inout TaskGroup<(CardSet.ID, ExpansionOwnershipSummary?)>) {
                        guard nextIndex < pending.count else { return }
                        let (set, metadata) = pending[nextIndex]
                        nextIndex += 1
                        group.addTask {
                            do {
                                let cards = try await localRepo.cards(set: set)
                                return (set.id, BuildExpansionOwnershipSummaryUseCase().execute(
                                    set: set,
                                    cards: cards,
                                    metadata: metadata,
                                    ownerships: ownerships
                                ))
                            } catch {
                                localLogger?.warning(
                                    "Ownership summary failed for set \(set.code): \(error)"
                                )
                                return (set.id, nil)
                            }
                        }
                    }
                    for _ in 0 ..< min(4, pending.count) { enqueueNext(group: &group) }

                    for await (setID, summary) in group {
                        guard !Task.isCancelled else { return }
                        if let summary {
                            self.ownershipBySetID[setID] = summary
                            self.scheduleSummaryRefresh()
                        }
                        enqueueNext(group: &group)
                    }
                }
                flushSummaryRefresh()
            } catch {
                logger?.warning("Failed loading ownerships for collection overview: \(error)")
            }
        }
    }

    private func upsertMetadata(_ metadata: ExpansionComputedMetadata) {
        metadataBySetID[metadata.setID] = metadata
        metadataLoadedCount = metadataBySetID.count
        scheduleSummaryRefresh()
    }

    private func makeGroupedSummaries(from seriesWithSets: [(Series, [CardSet])]) -> [(Series, [CollectionSetSummary])] {
        seriesWithSets.map { series, sets in
            (series, sets.map { cardSet in
                CollectionSetSummary(
                    cardSet: cardSet,
                    metadata: metadataBySetID[cardSet.id],
                    ownershipSummary: ownershipBySetID[cardSet.id]
                )
            })
        }
    }

    private func applyFilters() {
        let sorted = applySortMode(to: groupedSummaries)
        let query = searchText.normalizedForSearch

        guard !query.isEmpty else {
            filteredGroupedSummaries = sorted
            return
        }

        filteredGroupedSummaries = sorted.compactMap { series, summaries in
            let filtered = summaries.filter { summary in
                (searchTextBySetID[summary.cardSet.id] ?? "").contains(query)
            }
            return filtered.isEmpty ? nil : (series, filtered)
        }
    }

    private func applySortMode(to grouped: [(Series, [CollectionSetSummary])]) -> [(Series, [CollectionSetSummary])] {
        switch sortMode {
        case .releaseDate:
            grouped
                .sorted { $0.0.sortOrder > $1.0.sortOrder }
                .map { series, summaries in
                    (series, summaries.sorted { $0.cardSet.sortOrder > $1.cardSet.sortOrder })
                }
        case .name:
            grouped
                .sorted { $0.0.name.localizedStandardCompare($1.0.name) == .orderedAscending }
                .map { series, summaries in
                    (series, summaries.sorted { $0.cardSet.name.localizedStandardCompare($1.cardSet.name) == .orderedAscending })
                }
        }
    }
}
