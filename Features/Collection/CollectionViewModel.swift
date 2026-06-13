import Foundation

enum CollectionSortMode: CaseIterable {
    case releaseDate
    case name

    var label: String {
        switch self {
        case .releaseDate: return "Data di uscita"
        case .name: return "Nome"
        }
    }
}

@MainActor
final class CollectionViewModel: ObservableObject {
    @Published private(set) var groupedSummaries: [(Series, [CollectionSetSummary])] = []
    @Published private(set) var filteredGroupedSummaries: [(Series, [CollectionSetSummary])] = []
    @Published private(set) var isLoading = false
    @Published private(set) var isPreloadingMetadata = false
    @Published private(set) var metadataLoadedCount = 0
    @Published private(set) var metadataFailuresCount = 0
    @Published private(set) var errorMessage: String?

    @Published var searchText = "" {
        didSet { applyFilters() }
    }

    @Published var sortMode: CollectionSortMode = .releaseDate {
        didSet { applyFilters() }
    }

    private let cardSetRepository: CardSetRepository
    private let preloadExpansionMetadataUseCase: PreloadExpansionMetadataUseCase?
    private let language: CardLanguage
    private let logger: AppLogger?

    private var seriesWithSets: [(Series, [CardSet])] = []
    private var metadataBySetID: [CardSet.ID: ExpansionComputedMetadata] = [:]
    private var preloadTask: Task<Void, Never>?

    init(
        cardSetRepository: CardSetRepository,
        preloadExpansionMetadataUseCase: PreloadExpansionMetadataUseCase? = nil,
        language: CardLanguage = CardLanguage(identifier: "it-IT"),
        logger: AppLogger? = nil
    ) {
        self.cardSetRepository = cardSetRepository
        self.preloadExpansionMetadataUseCase = preloadExpansionMetadataUseCase
        self.language = language
        self.logger = logger
    }

    deinit {
        preloadTask?.cancel()
    }

    func load() async {
        preloadTask?.cancel()

        isLoading = true
        isPreloadingMetadata = false
        metadataLoadedCount = 0
        metadataFailuresCount = 0
        errorMessage = nil

        do {
            let loaded = try await cardSetRepository.setsBySeries(language: language)
            seriesWithSets = loaded
            let allSets = loaded.flatMap(\.1)
            groupedSummaries = makeGroupedSummaries(from: loaded)
            applyFilters()
            startMetadataPreload(for: allSets)
        } catch {
            logger?.error("Failed loading collection sets: \(error)")
            seriesWithSets = []
            groupedSummaries = []
            filteredGroupedSummaries = []
            errorMessage = "Non riesco a caricare le espansioni. Riprova tra poco."
        }

        isLoading = false
    }

    var totalSetsCount: Int {
        groupedSummaries.flatMap(\.1).count
    }

    var filteredSetsCount: Int {
        filteredGroupedSummaries.flatMap(\.1).count
    }

    private func startMetadataPreload(for sets: [CardSet]) {
        guard let preloadExpansionMetadataUseCase else { return }

        isPreloadingMetadata = true

        preloadTask = Task { [weak self] in
            guard let self else { return }

            let result = await preloadExpansionMetadataUseCase.execute(
                sets: sets
            ) { [weak self] metadata in
                await self?.upsertMetadata(metadata)
            }

            metadataFailuresCount = result.failures.count
            isPreloadingMetadata = false

            if !result.failures.isEmpty {
                logger?.warning("Expansion metadata preload completed with \(result.failures.count) failures")
            }
        }
    }

    private func upsertMetadata(_ metadata: ExpansionComputedMetadata) {
        metadataBySetID[metadata.setID] = metadata
        metadataLoadedCount = metadataBySetID.count
        groupedSummaries = makeGroupedSummaries(from: seriesWithSets)
        applyFilters()
    }

    private func makeGroupedSummaries(from seriesWithSets: [(Series, [CardSet])]) -> [(Series, [CollectionSetSummary])] {
        seriesWithSets.map { series, sets in
            (series, sets.map { cardSet in
                CollectionSetSummary(cardSet: cardSet, metadata: metadataBySetID[cardSet.id])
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
                summary.cardSet.name.normalizedForSearch.contains(query) ||
                    summary.cardSet.abbreviation.normalizedForSearch.contains(query) ||
                    summary.cardSet.code.normalizedForSearch.contains(query)
            }
            return filtered.isEmpty ? nil : (series, filtered)
        }
    }

    private func applySortMode(to grouped: [(Series, [CollectionSetSummary])]) -> [(Series, [CollectionSetSummary])] {
        switch sortMode {
        case .releaseDate:
            return grouped
                .sorted { $0.0.sortOrder < $1.0.sortOrder }
                .map { series, summaries in
                    (series, summaries.sorted { $0.cardSet.sortOrder < $1.cardSet.sortOrder })
                }
        case .name:
            return grouped
                .sorted { $0.0.name.localizedStandardCompare($1.0.name) == .orderedAscending }
                .map { series, summaries in
                    (series, summaries.sorted { $0.cardSet.name.localizedStandardCompare($1.cardSet.name) == .orderedAscending })
                }
        }
    }
}
