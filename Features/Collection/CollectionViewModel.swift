import Foundation

@MainActor
final class CollectionViewModel: ObservableObject {
    @Published private(set) var sets: [CardSet] = []
    @Published private(set) var summaries: [CollectionSetSummary] = []
    @Published private(set) var filteredSummaries: [CollectionSetSummary] = []
    @Published private(set) var isLoading = false
    @Published private(set) var isPreloadingMetadata = false
    @Published private(set) var metadataLoadedCount = 0
    @Published private(set) var metadataFailuresCount = 0
    @Published private(set) var errorMessage: String?

    @Published var searchText = "" {
        didSet {
            applyFilters()
        }
    }

    private let cardSetRepository: CardSetRepository
    private let preloadExpansionMetadataUseCase: PreloadExpansionMetadataUseCase?
    private let language: CardLanguage
    private let logger: AppLogger?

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
            let loadedSets = try await cardSetRepository.sets(language: language)

            sets = loadedSets
            summaries = makeSummaries(from: loadedSets)
            applyFilters()
            startMetadataPreload(for: loadedSets)
        } catch {
            logger?.error("Failed loading collection sets: \(error)")

            sets = []
            summaries = []
            filteredSummaries = []
            errorMessage = "Non riesco a caricare le espansioni. Riprova tra poco."
        }

        isLoading = false
    }

    private func startMetadataPreload(for sets: [CardSet]) {
        guard let preloadExpansionMetadataUseCase else {
            return
        }

        isPreloadingMetadata = true

        preloadTask = Task {
            let result = await preloadExpansionMetadataUseCase.execute(
                sets: sets
            ) { [weak self] metadata in
                await MainActor.run {
                    self?.upsertMetadata(metadata)
                }
            }

            await MainActor.run {
                self.metadataFailuresCount = result.failures.count
                self.isPreloadingMetadata = false

                if !result.failures.isEmpty {
                    self.logger?.warning("Expansion metadata preload completed with \(result.failures.count) failures")
                }
            }
        }
    }

    private func upsertMetadata(_ metadata: ExpansionComputedMetadata) {
        metadataBySetID[metadata.setID] = metadata
        metadataLoadedCount = metadataBySetID.count
        summaries = makeSummaries(from: sets)
        applyFilters()
    }

    private func makeSummaries(from sets: [CardSet]) -> [CollectionSetSummary] {
        sets.map { cardSet in
            CollectionSetSummary(
                cardSet: cardSet,
                metadata: metadataBySetID[cardSet.id]
            )
        }
    }

    private func applyFilters() {
        let query = searchText.normalizedForSearch

        guard !query.isEmpty else {
            filteredSummaries = summaries
            return
        }

        filteredSummaries = summaries.filter { summary in
            summary.cardSet.name.normalizedForSearch.contains(query) ||
                summary.cardSet.abbreviation.normalizedForSearch.contains(query) ||
                summary.cardSet.code.normalizedForSearch.contains(query)
        }
    }
}
