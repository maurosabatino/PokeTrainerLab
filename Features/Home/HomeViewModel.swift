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
    private(set) var featuredDeckCard: PokemonCard?
    /// Trimmed profile name for the greeting; empty means greet without
    /// a name instead of inventing one.
    private(set) var displayName = ""
    private(set) var greetingPeriod = HomeGreetingPeriod(date: Date())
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
    private let deckRepository: DeckRepository
    private let dashboardData: any HomeDashboardDataProviding
    private let userProfileRepository: any UserProfileRepository
    private let analyzeDeckGapUseCase: AnalyzeDeckGapUseCase
    private let banListRepository: (any BanListRepository)?

    init(
        cardRepository: CardRepository,
        deckRepository: DeckRepository,
        dashboardData: any HomeDashboardDataProviding,
        userProfileRepository: any UserProfileRepository,
        analyzeDeckGapUseCase: AnalyzeDeckGapUseCase = AnalyzeDeckGapUseCase(),
        banListRepository: (any BanListRepository)? = nil,
        logger: AppLogger? = nil
    ) {
        self.logger = logger
        self.cardRepository = cardRepository
        self.deckRepository = deckRepository
        self.dashboardData = dashboardData
        self.userProfileRepository = userProfileRepository
        self.analyzeDeckGapUseCase = analyzeDeckGapUseCase
        self.banListRepository = banListRepository
    }

    func load(now: Date = Date()) async {
        isLoading = true
        defer { isLoading = false }

        let profile = userProfileRepository.load()
        displayName = profile.displayName
            .trimmingCharacters(in: .whitespacesAndNewlines)
        greetingPeriod = HomeGreetingPeriod(date: now)
        let language = profile.cardLanguage
        currentLanguage = language.identifier

        do {
            async let aggregatesTask = dashboardData.aggregates(language: language)
            async let decksTask = deckRepository.decks()

            let aggregates = try await aggregatesTask
            let decks = try await decksTask
            applyAggregates(aggregates)
            activeDeckValidationFormat = profile.competitiveFormat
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
        seriesProgresses = aggregates.seriesProgress
            .map {
                SeriesProgress(
                    name: $0.seriesID.uppercased(),
                    totalCards: $0.totalCards,
                    ownedCards: $0.ownedCards
                )
            }
            .sorted {
                if $0.progress != $1.progress { return $0.progress > $1.progress }
                return $0.name < $1.name
            }
        setsWithLogoCount = diagnosticSetRows.filter(\.hasLogo).count
        setsWithSymbolCount = diagnosticSetRows.filter(\.hasSymbol).count
        setsWithZeroCardsCount = diagnosticSetRows.filter { $0.actualCount == 0 }.count
        setsWithCountMismatchCount = diagnosticSetRows.filter {
            $0.expectedCount > 0 && $0.actualCount != $0.expectedCount
        }.count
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
            activeDeckTotalCount = 0
            activeDeckValidationIssues = []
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
        featuredDeckCard = HomeDashboardBuilder.mainCard(
            deck: firstDeck, cardsByVariantID: cardsByVariantID
        )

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
        activeDeckValidationIssues = ValidateDeckUseCase(
            banLists: banListRepository?.banLists ?? .empty
        ).execute(
            deck: firstDeck,
            catalog: Array(cardsByVariantID.values),
            format: activeDeckValidationFormat
        )
    }
}
