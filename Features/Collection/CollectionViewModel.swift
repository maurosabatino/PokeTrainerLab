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
    private(set) var metadataFailuresCount = 0
    private(set) var errorMessage: String?

    var searchText = "" {
        didSet { applyFilters() }
    }

    var sortMode: CollectionSortMode = .releaseDate {
        didSet {
            guard oldValue != sortMode else { return }
            sortSets()
            publishSummaries()
        }
    }

    private let cardRepository: CardRepository
    private let cardSetRepository: CardSetRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let preloadExpansionMetadataUseCase: PreloadExpansionMetadataUseCase?
    private let language: CardLanguage
    private let logger: AppLogger?

    @ObservationIgnored private var seriesWithSets: [(Series, [CardSet])] = []
    @ObservationIgnored private var sortedSeriesWithSets: [(Series, [CardSet])] = []
    @ObservationIgnored private var searchTextBySetID: [CardSet.ID: String] = [:]
    @ObservationIgnored private var metadataBySetID: [CardSet.ID: ExpansionComputedMetadata] = [:]
    @ObservationIgnored private var ownershipBySetID: [CardSet.ID: ExpansionOwnershipSummary] = [:]
    @ObservationIgnored private var loadGeneration = UUID()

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

    func load() async {
        PerformanceSignpost.event("Collection.Open")
        let generation = UUID()
        loadGeneration = generation
        isLoading = groupedSummaries.isEmpty
        isPreloadingMetadata = false
        errorMessage = nil
        defer {
            if loadGeneration == generation {
                isLoading = false
                isPreloadingMetadata = false
            }
        }

        do {
            let index = try await Self.loadSetIndex(repository: cardSetRepository, language: language)
            guard isCurrent(generation) else { return }
            seriesWithSets = index.groups
            searchTextBySetID = index.searchText
            metadataBySetID = metadataBySetID.filter { index.hashes[$0.key] == $0.value.setHash }
            ownershipBySetID = ownershipBySetID.filter { metadataBySetID[$0.key] != nil }
            metadataFailuresCount = 0
            sortSets()
            publishSummaries()
            PerformanceSignpost.event("Collection.InitialSummariesPublished")
            isLoading = false
            await enrichSets(index.sets, generation: generation)
        } catch {
            guard isCurrent(generation) else { return }
            logger?.error("Failed loading collection sets: \(error)")
            errorMessage = L10n.Collection.loadError
        }
    }

    private struct SetIndex: Sendable {
        let groups: [(Series, [CardSet])]
        let sets: [CardSet]
        let searchText: [CardSet.ID: String]
        let hashes: [CardSet.ID: String]
    }

    @concurrent
    private nonisolated static func loadSetIndex(repository: CardSetRepository, language: CardLanguage) async throws -> SetIndex {
        let interval = PerformanceSignpost.begin("Collection.SetIndex")
        defer { PerformanceSignpost.end("Collection.SetIndex", interval) }
        var groups = try await repository.setsBySeries(language: language)
        if language != .japanese, let japanese = try? await repository.setsBySeries(language: .japanese) {
            groups += japanese
        }
        try Task.checkCancellation()
        let sets = groups.flatMap(\.1)
        var searchText: [CardSet.ID: String] = [:]
        var hashes: [CardSet.ID: String] = [:]
        for set in sets where hashes[set.id] == nil {
            searchText[set.id] = [set.name, set.abbreviation, set.code].map(\.normalizedForSearch).joined(separator: " ")
            hashes[set.id] = set.hash
        }
        return SetIndex(groups: groups, sets: sets, searchText: searchText, hashes: hashes)
    }

    private func isCurrent(_ generation: UUID) -> Bool {
        !Task.isCancelled && loadGeneration == generation
    }

    var totalSetsCount: Int {
        groupedSummaries.reduce(0) { $0 + $1.1.count }
    }

    var filteredSetsCount: Int {
        filteredGroupedSummaries.reduce(0) { $0 + $1.1.count }
    }

    private func enrichSets(_ sets: [CardSet], generation: UUID) async {
        guard let preloadExpansionMetadataUseCase, !sets.isEmpty else { return }
        isPreloadingMetadata = true

        let ownedBySet = await Self.loadOwnedCardsBySet(
            cardRepository: cardRepository, ownershipRepository: cardOwnershipRepository,
            logger: logger
        )
        guard isCurrent(generation) else { return }
        let result = await Self.buildEnrichment(sets: sets, preload: preloadExpansionMetadataUseCase, ownedBySet: ownedBySet)
        guard isCurrent(generation) else { return }
        metadataBySetID.merge(result.metadata) { _, latest in latest }
        ownershipBySetID.merge(result.ownership) { _, latest in latest }
        metadataFailuresCount = result.failureCount
        publishSummaries()
    }

    private struct Enrichment: Sendable {
        var metadata: [CardSet.ID: ExpansionComputedMetadata] = [:]
        var ownership: [CardSet.ID: ExpansionOwnershipSummary] = [:]
        var failureCount = 0
    }

    @concurrent
    private nonisolated static func buildEnrichment(
        sets: [CardSet], preload: PreloadExpansionMetadataUseCase, ownedBySet: [CardLanguage: [String: [CardSummary]]]?
    ) async -> Enrichment {
        guard !Task.isCancelled else { return Enrichment() }
        let result = await preload.execute(sets: sets)
        let setsByID = Dictionary(sets.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let builder = BuildExpansionOwnershipSummaryUseCase()
        let interval = PerformanceSignpost.begin("Collection.BuildOwnershipSummaries")
        defer { PerformanceSignpost.end("Collection.BuildOwnershipSummaries", interval) }
        var enrichment = Enrichment(failureCount: result.failures.count)
        for metadata in result.metadata {
            guard !Task.isCancelled else { return Enrichment() }
            enrichment.metadata[metadata.setID] = metadata
            if let ownedBySet, let set = setsByID[metadata.setID] {
                enrichment.ownership[metadata.setID] = builder.execute(
                    set: set, ownedCards: ownedBySet[set.language]?[set.code] ?? [], metadata: metadata
                )
            }
        }
        return enrichment
    }

    @concurrent
    private nonisolated static func loadOwnedCardsBySet(
        cardRepository: CardRepository, ownershipRepository: CardOwnershipRepository?,
        logger: AppLogger?
    ) async -> [CardLanguage: [String: [CardSummary]]]? {
        guard let ownershipRepository else { return nil }
        let interval = PerformanceSignpost.begin("Collection.OwnedCardProjection")
        defer { PerformanceSignpost.end("Collection.OwnedCardProjection", interval) }
        do {
            let ownedIDs = try await ownershipRepository.ownerships().filter(\.isOwned).map(\.variantID)
            try Task.checkCancellation()
            guard !ownedIDs.isEmpty else { return [:] }
            let cards = try await cardRepository.cardSummaries(variantIDs: Array(Set(ownedIDs)))
            return Dictionary(grouping: cards, by: \.language).mapValues { Dictionary(grouping: $0, by: \.setCode) }
        } catch is CancellationError {
            return nil
        } catch {
            logger?.warning("Failed loading ownerships for collection overview: \(error)")
            return nil
        }
    }

    private func publishSummaries() {
        let interval = PerformanceSignpost.begin("Collection.PublishSummaries")
        defer { PerformanceSignpost.end("Collection.PublishSummaries", interval) }
        groupedSummaries = sortedSeriesWithSets.map { series, sets in
            (series, sets.map { set in
                CollectionSetSummary(cardSet: set, metadata: metadataBySetID[set.id], ownershipSummary: ownershipBySetID[set.id])
            })
        }
        applyFilters()
    }

    private func applyFilters() {
        let query = searchText.normalizedForSearch

        guard !query.isEmpty else {
            filteredGroupedSummaries = groupedSummaries
            return
        }

        filteredGroupedSummaries = groupedSummaries.compactMap { series, summaries in
            let filtered = summaries.filter { summary in
                (searchTextBySetID[summary.cardSet.id] ?? "").contains(query)
            }
            return filtered.isEmpty ? nil : (series, filtered)
        }
    }

    private func sortSets() {
        switch sortMode {
        case .releaseDate:
            sortedSeriesWithSets = seriesWithSets
                .sorted { $0.0.sortOrder > $1.0.sortOrder }
                .map { series, sets in
                    (series, sets.sorted { $0.sortOrder > $1.sortOrder })
                }
        case .name:
            sortedSeriesWithSets = seriesWithSets
                .sorted { $0.0.name.localizedStandardCompare($1.0.name) == .orderedAscending }
                .map { series, sets in
                    (series, sets.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending })
                }
        }
    }
}
