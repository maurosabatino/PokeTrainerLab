import Foundation
import Observation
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

    // MARK: - Dashboard stats

    private(set) var overallProgress: Double = 0.0
    private(set) var totalCardsCount: Int = 0
    private(set) var totalOwnedCardsCount: Int = 0
    private(set) var seriesProgresses: [SeriesProgress] = []

    // MARK: - Active deck & gaps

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
    private(set) var diagnosticSetRows: [HomeDiagnosticSetRow] = []

    private(set) var errorMessage: String?
    private(set) var isLoading = false

    private let cardRepository: CardRepository
    private let cardSetRepository: CardSetRepository
    private let cardOwnershipRepository: CardOwnershipRepository
    private let deckRepository: DeckRepository
    private let dashboardData: any HomeDashboardDataProviding
    private let userProfileRepository: any UserProfileRepository
    private let analyzeDeckGapUseCase: AnalyzeDeckGapUseCase
    private let validateDeckUseCase: ValidateDeckUseCase

    init(
        cardRepository: CardRepository,
        cardSetRepository: CardSetRepository,
        cardOwnershipRepository: CardOwnershipRepository,
        deckRepository: DeckRepository,
        dashboardData: any HomeDashboardDataProviding,
        userProfileRepository: any UserProfileRepository,
        analyzeDeckGapUseCase: AnalyzeDeckGapUseCase = AnalyzeDeckGapUseCase(),
        validateDeckUseCase: ValidateDeckUseCase = ValidateDeckUseCase(),
        logger: AppLogger? = nil
    ) {
        self.logger = logger
        self.cardRepository = cardRepository
        self.cardSetRepository = cardSetRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.dashboardData = dashboardData
        self.userProfileRepository = userProfileRepository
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
            async let aggregatesTask = dashboardData.aggregates(language: language)
            async let ownershipsTask = cardOwnershipRepository.ownerships()
            async let decksTask = deckRepository.decks()
            async let setsTask = cardSetRepository.sets(language: language)

            let aggregates = try await aggregatesTask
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

            applyAggregates(aggregates)
            try await loadFeatured(setCode: aggregates.featuredSetCode, sets: sets, ownerships: ownerships)
            try await loadActiveDeck(
                decks: decks,
                language: language,
                ownedCopiesByDeckLimitID: aggregates.ownedCopiesByDeckLimitID
            )
            errorMessage = nil
        } catch {
            logger?.error("Home loading failed: \(error)")
            errorMessage = String(describing: error)
        }
    }

    private func applyAggregates(_ aggregates: HomeDashboardAggregates) {
        cardsByLanguage = aggregates.cardsByLanguage.sorted { $0.key < $1.key }
        cardsByProvider = aggregates.cardsByProvider.sorted { $0.key < $1.key }
        seriesCount = aggregates.seriesCount
        setsCount = aggregates.setsCount
        cardsCount = aggregates.totalCards
        diagnosticSetRows = aggregates.diagnosticSetRows
        totalCardsCount = aggregates.totalCards
        totalOwnedCardsCount = aggregates.ownedCards
        overallProgress = totalCardsCount > 0
            ? Double(totalOwnedCardsCount) / Double(totalCardsCount) : 0.0
        seriesProgresses = aggregates.seriesProgress.map {
            SeriesProgress(name: $0.seriesID.uppercased(), totalCards: $0.totalCards, ownedCards: $0.ownedCards)
        }
        setsWithLogoCount = diagnosticSetRows.filter(\.hasLogo).count
        setsWithSymbolCount = diagnosticSetRows.filter(\.hasSymbol).count
        setsWithZeroCardsCount = diagnosticSetRows.filter { $0.actualCount == 0 }.count
        setsWithCountMismatchCount = diagnosticSetRows.filter {
            $0.expectedCount > 0 && $0.actualCount != $0.expectedCount
        }.count
    }

    private func loadFeatured(setCode: String?, sets: [CardSet], ownerships: [CardOwnership]) async throws {
        featuredSet = setCode.flatMap { code in sets.first { $0.code == code } }
        guard let featuredSet else {
            featuredCards = []
            return
        }
        // Single-set lookup only: the featured strip never needs the catalog.
        let setCards = try await cardRepository.cards(set: featuredSet)
        let ownedIDs = Set(ownerships.filter(\.isOwned).map(\.variantID))
        featuredCards = Array(
            setCards
                .filter { $0.images.front != nil }
                .sorted {
                    let lhs = ownedIDs.contains($0.id) ? 0 : 1
                    let rhs = ownedIDs.contains($1.id) ? 0 : 1
                    return (lhs, $0.id) < (rhs, $1.id)
                }
                .prefix(3)
        )
    }

    private func loadActiveDeck(
        decks: [Deck],
        language: CardLanguage,
        ownedCopiesByDeckLimitID: [String: Int]
    ) async throws {
        guard let firstDeck = decks.first else {
            activeDeck = nil
            featuredDeckCard = nil
            activeDeckGaps = []
            activeDeckOwnedCount = 0
            return
        }
        activeDeck = firstDeck
        activeDeckTotalCount = firstDeck.totalCardsCount

        // Resolve only the printings this deck references, one bounded
        // deck-limit lookup per distinct identity in the deck.
        var cardsByVariantID: [String: PokemonCard] = [:]
        for deckLimitID in Set(firstDeck.cards.map(\.deckLimitID)) {
            let matches = try await cardRepository.cards(
                matchingDeckLimitID: deckLimitID, language: language
            )
            for card in matches {
                cardsByVariantID[card.id] = card
            }
        }
        featuredDeckCard = firstDeck.cards.compactMap { cardsByVariantID[$0.variantID] }.first

        // Ownership arrives pre-aggregated by deck-limit identity from SQL;
        // present it to the gap use case as one ownership row per identity,
        // keyed on a variant the deck itself references.
        let representativeVariantByDeckLimitID = Dictionary(
            firstDeck.cards.map { ($0.deckLimitID, $0.variantID) },
            uniquingKeysWith: { first, _ in first }
        )
        let ownerships = representativeVariantByDeckLimitID.map { deckLimitID, variantID in
            CardOwnership(variantID: variantID, copiesCount: ownedCopiesByDeckLimitID[deckLimitID] ?? 0)
        }
        let gapAnalysis = analyzeDeckGapUseCase.execute(
            deck: firstDeck,
            ownerships: ownerships,
            cardsByVariantID: cardsByVariantID
        )
        activeDeckGaps = gapAnalysis.gaps.filter { $0.missing > 0 }
        activeDeckOwnedCount = gapAnalysis.totalOwned
    }
}
