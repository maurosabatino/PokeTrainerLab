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
    private(set) var collectionArtwork: URL?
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
    private(set) var diagnostics: HomeDashboardDiagnostics?
    private(set) var diagnosticsErrorMessage: String?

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
        guard !isLoading else { return }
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
            try Task.checkCancellation()
            applyAggregates(aggregates)
            let decks = try await decksTask
            try Task.checkCancellation()
            activeDeckValidationFormat = profile.competitiveFormat
            try await loadActiveDeck(
                decks: decks,
                language: language,
                ownedCopiesByDeckLimitID: aggregates.ownedCopiesByDeckLimitID
            )
            errorMessage = nil
        } catch is CancellationError {
            return
        } catch {
            logger?.error("Home loading failed: \(error)")
            errorMessage = String(describing: error)
        }
    }

    /// Optional decoration must not delay the dashboard or touch every
    /// catalog row. Resolve only the newest owned printing IDs.
    func loadCollectionArtwork(from ownershipRepository: (any CardOwnershipRepository)?) async {
        guard let ownershipRepository else { return }
        let language = userProfileRepository.load().cardLanguage
        do {
            let url = try await Self.recentArtwork(
                ownershipRepository: ownershipRepository,
                cardRepository: cardRepository,
                language: language
            )
            try Task.checkCancellation()
            collectionArtwork = url
        } catch is CancellationError {
            return
        } catch {
            // The collection entry and its counts remain usable offline.
            logger?.warning("Home collection artwork unavailable: \(error)")
        }
    }

    @concurrent
    private nonisolated static func recentArtwork(
        ownershipRepository: any CardOwnershipRepository,
        cardRepository: any CardRepository,
        language: CardLanguage
    ) async throws -> URL? {
        let ownerships = try await ownershipRepository.ownerships()
        try Task.checkCancellation()
        let recentIDs = ownerships.filter(\.isOwned).sorted { lhs, rhs in
            let left = lhs.updatedAt ?? .distantPast
            let right = rhs.updatedAt ?? .distantPast
            return left == right ? lhs.variantID < rhs.variantID : left > right
        }
        .prefix(16)
        .map(\.variantID)
        guard !recentIDs.isEmpty else { return nil }

        let summaries = try await cardRepository.cardSummaries(variantIDs: recentIDs)
        try Task.checkCancellation()
        let byID = Dictionary(grouping: summaries, by: \.id)
        for id in recentIDs {
            let candidates = byID[id] ?? []
            if let url = candidates.first(where: { $0.language == language && $0.images.front != nil })?.images.front {
                return url
            }
        }
        for id in recentIDs {
            if let url = byID[id]?.compactMap(\.images.front).first { return url }
        }
        return nil
    }

    private func applyAggregates(_ aggregates: HomeDashboardAggregates) {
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

    }

    func loadDiagnostics() async {
        diagnostics = nil
        diagnosticsErrorMessage = nil
        let language = userProfileRepository.load().cardLanguage
        do {
            let snapshot = try await dashboardData.diagnostics(language: language)
            try Task.checkCancellation()
            diagnostics = snapshot
        } catch is CancellationError {
            return
        } catch {
            logger?.error("Home diagnostics failed: \(error)")
            diagnosticsErrorMessage = L10n.Common.errorTitle
        }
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
