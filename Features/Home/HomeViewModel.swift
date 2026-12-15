import Foundation
import Observation
import PokeTrainerLabData
import PokeTrainerLabDomain

public struct SeriesProgress: Identifiable, Sendable, Hashable {
    public var id: String {
        name
    }

    public let name: String
    public let totalCards: Int
    public let ownedCards: Int
    public var progress: Double {
        totalCards > 0 ? Double(ownedCards) / Double(totalCards) : 0.0
    }
}

@Observable
@MainActor
final class HomeViewModel {
    private(set) var featuredCards: [PokemonCard] = []
    private(set) var featuredSet: CardSet?
    private(set) var featuredDeckCard: PokemonCard?
    private let logger: AppLogger?

    // MARK: - Dashboard Stats

    private(set) var overallProgress: Double = 0.0
    private(set) var totalCardsCount: Int = 0
    private(set) var totalOwnedCardsCount: Int = 0
    private(set) var seriesProgresses: [SeriesProgress] = []

    // MARK: - Active Deck & Gaps

    private(set) var activeDeck: Deck?
    private(set) var activeDeckGaps: [CardGap] = []
    private(set) var activeDeckOwnedCount: Int = 0
    private(set) var activeDeckTotalCount: Int = 60

    // MARK: - Active Deck Validation

    /// Format the active deck was validated against: the competitive format
    /// chosen in Settings (`UserProfile.competitiveFormat`).
    private(set) var activeDeckValidationFormat: DeckFormat = .standard
    private(set) var activeDeckValidationIssues: [DeckValidationIssue] = []

    var isActiveDeckValid: Bool {
        activeDeck != nil && activeDeckValidationIssues.isEmpty
    }

    // MARK: - Database Diagnostics (Original Home data)

    private(set) var currentLanguage: String = ""
    private(set) var seriesCount: Int = 0
    private(set) var setsCount: Int = 0
    private(set) var cardsCount: Int = 0
    private(set) var cardsByLanguage: [(String, Int)] = []
    private(set) var cardsByProvider: [(String, Int)] = []
    private(set) var setsWithLogoCount: Int = 0
    private(set) var setsWithSymbolCount: Int = 0
    private(set) var setsWithZeroCardsCount: Int = 0
    private(set) var setsWithCountMismatchCount: Int = 0
    private(set) var pokemonCount: Int = 0
    private(set) var trainerCount: Int = 0
    private(set) var energyCount: Int = 0
    private(set) var unknownTypeCount: Int = 0
    private(set) var cardsWithAbilitiesCount: Int = 0
    private(set) var highDamageCardsCount: Int = 0
    private(set) var aceSpecCount: Int = 0
    private(set) var pokemonExCount: Int = 0
    private(set) var megaPokemonExCount: Int = 0
    private(set) var basicEnergyCount: Int = 0
    private(set) var specialEnergyCount: Int = 0
    private(set) var unknownEnergyCount: Int = 0
    private(set) var cardsWithFrontImageCount: Int = 0
    private(set) var cardsWithoutFrontImageCount: Int = 0
    private(set) var cardsWithFoilImageCount: Int = 0
    private(set) var cardsWithMissingRegulationMarkCount: Int = 0
    private(set) var diagnosticSetRows: [AppDatabase.DiagnosticSetRow] = []

    private(set) var errorMessage: String?
    private(set) var isLoading = false

    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository
    private let deckRepository: DeckRepository
    private let database: AppDatabase
    private let userProfileRepository: any UserProfileRepository
    private let filterCardsUseCase: FilterCardsUseCase
    private let buildCardSearchIndexUseCase: BuildCardSearchIndexUseCase
    private let analyzeDeckGapUseCase: AnalyzeDeckGapUseCase
    private let validateDeckUseCase: ValidateDeckUseCase

    init(
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository,
        deckRepository: DeckRepository,
        database: AppDatabase,
        userProfileRepository: any UserProfileRepository,
        filterCardsUseCase: FilterCardsUseCase = FilterCardsUseCase(),
        buildCardSearchIndexUseCase: BuildCardSearchIndexUseCase = BuildCardSearchIndexUseCase(),
        analyzeDeckGapUseCase: AnalyzeDeckGapUseCase = AnalyzeDeckGapUseCase(),
        validateDeckUseCase: ValidateDeckUseCase = ValidateDeckUseCase(),
        logger: AppLogger? = nil
    ) {
        self.logger = logger
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.database = database
        self.userProfileRepository = userProfileRepository
        self.filterCardsUseCase = filterCardsUseCase
        self.buildCardSearchIndexUseCase = buildCardSearchIndexUseCase
        self.analyzeDeckGapUseCase = analyzeDeckGapUseCase
        self.validateDeckUseCase = validateDeckUseCase
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }

        let profile = userProfileRepository.load()
        let language = profile.cardLanguage
        currentLanguage = language.identifier

        do {
            // Load base diagnostic details
            async let cardsTask = cardRepository.cards()
            async let cardsByLanguageTask = database.cardCountByLanguage()
            async let cardsByProviderTask = database.cardCountByProvider(language: language.identifier)
            async let seriesCountTask = database.seriesCount()
            async let setsCountTask = database.setsCount(language: language.identifier)
            async let diagnosticRowsTask = database.diagnosticSetRows(language: language.identifier)
            async let ownershipsTask = cardOwnershipRepository.ownerships()
            async let decksTask = deckRepository.decks()
            async let setsTask = database.cardSetRepository.sets(language: language)

            let allCards = try await cardsTask
            let cards = allCards.filter { $0.language == language }
            let byLanguage = try await cardsByLanguageTask
            let byProvider = try await cardsByProviderTask
            seriesCount = try await seriesCountTask
            setsCount = try await setsCountTask
            diagnosticSetRows = try await diagnosticRowsTask
            let ownerships = try await ownershipsTask
            let decks = try await decksTask
            let sets = try await setsTask
            let ownedIDsForArtwork = Set(ownerships.filter(\.isOwned).map(\.variantID))
            let ownedSetCodes = Set(cards.filter { ownedIDsForArtwork.contains($0.id) }.map(\.setCode))
            let illustratedCards = Dictionary(grouping: cards.filter { $0.images.front != nil }, by: \.setCode)
            featuredSet = sets.first { ownedSetCodes.contains($0.code) }
                ?? sets.first { illustratedCards[$0.code] != nil }
            let candidates = featuredSet.flatMap { illustratedCards[$0.code] } ?? []
            featuredCards = Array(candidates.sorted {
                let lhs = ownedIDsForArtwork.contains($0.id) ? 0 : 1
                let rhs = ownedIDsForArtwork.contains($1.id) ? 0 : 1
                return (lhs, $0.id) < (rhs, $1.id)
            }.prefix(3))

            cardsByLanguage = byLanguage.sorted { $0.key < $1.key }
            cardsByProvider = byProvider.sorted { $0.key < $1.key }

            // Diagnostic stats
            applyCardStats(cards: cards)
            applySetCoverage(rows: diagnosticSetRows)

            // Collection Progress Calculations
            totalCardsCount = cards.count
            let ownedIDs = Set(ownerships.filter { $0.copiesCount > 0 }.map(\.variantID))
            totalOwnedCardsCount = cards.filter { ownedIDs.contains($0.id) }.count
            overallProgress = totalCardsCount > 0 ? Double(totalOwnedCardsCount) / Double(totalCardsCount) : 0.0

            // Group by series
            calculateSeriesProgresses(cards: cards, ownedIDs: ownedIDs)

            // Active deck gap analysis
            if let firstDeck = decks.first {
                activeDeck = firstDeck
                featuredDeckCard = firstDeck.cards.compactMap { entry in allCards.first { $0.id == entry.variantID } }.first
                activeDeckTotalCount = firstDeck.totalCardsCount

                let cardsMap = Dictionary(uniqueKeysWithValues: allCards.map { ($0.id, $0) })
                let gapAnalysis = analyzeDeckGapUseCase.execute(
                    deck: firstDeck,
                    ownerships: ownerships,
                    cardsByVariantID: cardsMap
                )
                activeDeckGaps = gapAnalysis.gaps.filter { $0.missing > 0 }
                activeDeckOwnedCount = gapAnalysis.totalOwned

                activeDeckValidationFormat = profile.competitiveFormat
                activeDeckValidationIssues = validateDeckUseCase.execute(
                    deck: firstDeck,
                    catalog: allCards,
                    format: profile.competitiveFormat
                )
            } else {
                activeDeck = nil
                featuredDeckCard = nil
                activeDeckGaps = []
                activeDeckOwnedCount = 0
                activeDeckValidationIssues = []
            }

            errorMessage = nil
        } catch {
            logger?.error("Home loading failed: \(error)")
            errorMessage = String(describing: error)
        }
    }

    private func calculateSeriesProgresses(cards: [PokemonCard], ownedIDs: Set<String>) {
        // We group sets to map setCode to series name
        // Wait, we can construct the mapping from diagnosticSetRows
        var codeToSeriesName: [String: String] = [:]
        for row in diagnosticSetRows {
            codeToSeriesName[row.setCode] = row.seriesID.uppercased()
        }

        var seriesCounts: [String: (total: Int, owned: Int)] = [:]
        for card in cards {
            let seriesName = codeToSeriesName[card.setCode] ?? "ALTRO"
            let isOwned = ownedIDs.contains(card.id)
            let current = seriesCounts[seriesName] ?? (0, 0)
            seriesCounts[seriesName] = (current.total + 1, current.owned + (isOwned ? 1 : 0))
        }

        seriesProgresses = seriesCounts.map { name, counts in
            SeriesProgress(name: name, totalCards: counts.total, ownedCards: counts.owned)
        }.sorted { $0.name < $1.name }
    }

    private func applyCardStats(cards: [PokemonCard]) {
        let index = buildCardSearchIndexUseCase.execute(cards: cards)
        cardsCount = cards.count

        pokemonCount = count(cards: cards, index: index, filter: CardFilter(cardTypes: [.pokemon]))
        trainerCount = count(cards: cards, index: index, filter: CardFilter(cardTypes: [.trainer]))
        energyCount = count(cards: cards, index: index, filter: CardFilter(cardTypes: [.energy]))
        unknownTypeCount = cards.filter { $0.cardType == .unknown }.count

        cardsWithAbilitiesCount = count(cards: cards, index: index, filter: CardFilter(tags: [.hasAbility]))
        highDamageCardsCount = count(cards: cards, index: index, filter: CardFilter(tags: [.highDamage]))
        aceSpecCount = count(cards: cards, index: index, filter: CardFilter(tags: [.aceSpec]))
        pokemonExCount = count(cards: cards, index: index, filter: CardFilter(tags: [.pokemonEx]))
        megaPokemonExCount = count(cards: cards, index: index, filter: CardFilter(tags: [.megaPokemonEx]))

        basicEnergyCount = cards.filter { $0.energyDetails?.kind == .basic }.count
        specialEnergyCount = cards.filter { $0.energyDetails?.kind == .special }.count
        unknownEnergyCount = cards.filter { $0.energyDetails?.kind == .unknown }.count

        cardsWithFrontImageCount = cards.filter { $0.images.front != nil }.count
        cardsWithoutFrontImageCount = cards.count - cardsWithFrontImageCount
        cardsWithFoilImageCount = cards.filter { $0.images.foil != nil }.count
        cardsWithMissingRegulationMarkCount = cards.filter {
            $0.cardType != .energy && ($0.regulationMark?.isEmpty ?? true)
        }.count
    }

    private func applySetCoverage(rows: [AppDatabase.DiagnosticSetRow]) {
        setsWithLogoCount = rows.filter(\.hasLogo).count
        setsWithSymbolCount = rows.filter(\.hasSymbol).count
        setsWithZeroCardsCount = rows.filter { $0.actualCount == 0 }.count
        setsWithCountMismatchCount = rows.filter {
            $0.expectedCount > 0 && $0.actualCount != $0.expectedCount
        }.count
    }

    private func count(
        cards: [PokemonCard],
        index: [PokemonCard.ID: CardSearchIndex],
        filter: CardFilter
    ) -> Int {
        filterCardsUseCase.execute(cards: cards, index: index, filter: filter).count
    }
}
