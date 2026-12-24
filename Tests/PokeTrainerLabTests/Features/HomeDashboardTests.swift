import PokeTrainerLabDomain
import Foundation
import Testing
@testable import PokeTrainerLab

@Suite(.serialized)
final class HomeDashboardBuilderTests {
    @Test
    func test_greetingPeriod_boundaries() {
        #expect(HomeGreetingPeriod(hour: 4) == .night)
        #expect(HomeGreetingPeriod(hour: 5) == .morning)
        #expect(HomeGreetingPeriod(hour: 11) == .morning)
        #expect(HomeGreetingPeriod(hour: 12) == .afternoon)
        #expect(HomeGreetingPeriod(hour: 17) == .afternoon)
        #expect(HomeGreetingPeriod(hour: 18) == .evening)
        #expect(HomeGreetingPeriod(hour: 22) == .evening)
        #expect(HomeGreetingPeriod(hour: 23) == .night)
        #expect(HomeGreetingPeriod(hour: 0) == .night)
    }

    @Test
    func test_upcomingEvents_futureOnlySoonestFirstCapped() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let past = PersonalEvent(title: "Past", startsAt: now.addingTimeInterval(-60))
        let atNow = PersonalEvent(title: "Now", startsAt: now)
        let future = (1 ... 10).map { offset in
            PersonalEvent(
                title: "Event \(offset)",
                startsAt: now.addingTimeInterval(Double(offset) * 3_600)
            )
        }
        let upcoming = HomeDashboardBuilder.upcomingEvents(
            events: [past, atNow] + future.reversed(), now: now
        )
        #expect((upcoming.count) == (HomeDashboardBuilder.upcomingLimit))
        #expect((upcoming.first?.title) == "Event 1")
        #expect((upcoming.last?.title) == "Event 8")
    }

    @Test
    func test_build_recentMatchesTrendAndStatistics() {
        let base = Date(timeIntervalSince1970: 1_000_000)
        let outcomes: [MatchOutcome] = [
            .win, .loss, .tie, .win, .win, .loss, .win, .tie, .win, .loss, .win, .win
        ]
        let matches = outcomes.enumerated().map { offset, outcome in
            MatchRecord(
                deckID: nil,
                opponentArchetype: DeckArchetype(name: "Opponent \(offset)"),
                outcome: outcome,
                playedAt: base.addingTimeInterval(Double(offset) * 86_400)
            )
        }
        let summary = HomeDashboardBuilder.build(HomeDashboardInput(
            events: [], matches: matches, watchAlerts: [],
            watchlistCount: 0, watchlistChecked: true, now: base
        ))
        #expect((summary.recentMatches.count) == 5)
        #expect((summary.recentMatches.first?.opponentArchetype.name) == "Opponent 11")
        #expect((summary.trendPoints.count) == 10)
        // Last ten chronologically: tie, win, win, loss, win, tie, win,
        // loss, win, win -> score 0.5+1+1+0+1+0.5+1+0+1+1 = 7.
        #expect(isApproximatelyEqual(summary.trendPoints.last?.scoreRate ?? 0, 0.7, accuracy: 0.0001))
        #expect((summary.recentStatistics.wins) == 6)
        #expect((summary.recentStatistics.losses) == 2)
        #expect((summary.recentStatistics.ties) == 2)
    }

    @Test
    func test_build_noMatches_emptyTrend() {
        let summary = HomeDashboardBuilder.build(HomeDashboardInput(
            events: [], matches: [], watchAlerts: [],
            watchlistCount: 0, watchlistChecked: false, now: Date()
        ))
        #expect(summary.recentMatches.isEmpty)
        #expect(summary.trendPoints.isEmpty)
        #expect((summary.recentStatistics.totalMatches) == 0)
    }

    @Test
    func test_missingSummary_countsCopiesAndDistinctCards() {
        let gaps = [
            CardGap(deckLimitID: "a", name: "A", required: 4, owned: 1),
            CardGap(deckLimitID: "b", name: "B", required: 2, owned: 2),
            CardGap(deckLimitID: "c", name: "C", required: 1, owned: 0)
        ]
        let summary = HomeDashboardBuilder.missingSummary(gaps: gaps)
        #expect((summary.copies) == 4)
        #expect((summary.distinctCards) == 2)
    }

    @Test
    func test_mainCard_prefersPokemonWithArtworkThenQuantity() {
        let trainer = Self.card(id: "trainer", name: "Trainer", type: .trainer, hasArtwork: true)
        let plain = Self.card(id: "plain", name: "Plain", type: .pokemon, hasArtwork: false)
        let ace = Self.card(id: "ace", name: "Ace", type: .pokemon, hasArtwork: true)
        let support = Self.card(id: "support", name: "Support", type: .pokemon, hasArtwork: true)
        let deck = Deck(name: "Deck", cards: [
            Self.deckCard(trainer, section: .trainer, quantity: 4),
            Self.deckCard(plain, section: .pokemon, quantity: 4),
            Self.deckCard(support, section: .pokemon, quantity: 2),
            Self.deckCard(ace, section: .pokemon, quantity: 3)
        ])
        let catalog = Dictionary(
            uniqueKeysWithValues: [trainer, plain, ace, support].map { ($0.id, $0) }
        )
        #expect((HomeDashboardBuilder.mainCard(deck: deck, cardsByVariantID: catalog)?.id) == "ace")
        #expect((HomeDashboardBuilder.mainCard(deck: deck, cardsByVariantID: [:])) == nil)
    }

    private static func deckCard(
        _ card: PokemonCard, section: DeckSection, quantity: Int
    ) -> DeckCard {
        DeckCard(
            variantID: card.id,
            functionalCardID: card.id,
            deckLimitID: card.id,
            section: section,
            quantity: quantity
        )
    }

    private static func card(
        id: String, name: String, type: CardType, hasArtwork: Bool
    ) -> PokemonCard {
        PokemonCard(
            id: id,
            identity: CardIdentity(
                variantID: id, functionalCardID: id, deckLimitID: id,
                localizedNameKey: id, archetypeID: id
            ),
            name: name, cardType: type, language: .appDefault, setCode: "sv01",
            collectorNumber: CollectorNumber(
                full: "001", numerator: "001", denominator: "", numeric: 1
            ),
            sourceMetadata: CardSourceMetadata(provider: .tcgDex),
            images: CardImages(
                front: hasArtwork ? URL(string: "https://example.com/\(id).png") : nil
            )
        )
    }
}

@MainActor
@Suite(.serialized)
final class HomeDashboardViewModelTests {
    @Test
    func test_load_watchlistAlertFromCacheAndChecked() async {
        let item = Self.watchItem()
        let viewModel = HomeDashboardViewModel()
        await viewModel.load(HomeDashboardViewModel.LoadRequest(
            personalEventRepository: StubEventRepository(events: []),
            matchRepository: StubMatchRepository(matches: []),
            priceWatchRepository: StubPriceWatchRepository(items: [item]),
            pricingProvider: StubPricingProvider(pricing: Self.pricing(low: 40)),
            logger: nil
        ))
        #expect((viewModel.summary.watchAlerts.count) == 1)
        #expect((viewModel.summary.watchAlerts.first?.priceEUR) == 40)
        #expect(viewModel.summary.watchlistChecked)
        #expect(!(viewModel.watchlistUnavailable))
    }

    @Test
    func test_load_watchlistWithoutCachedPrice_isUncheckedNotEmpty() async {
        let viewModel = HomeDashboardViewModel()
        await viewModel.load(HomeDashboardViewModel.LoadRequest(
            personalEventRepository: StubEventRepository(events: []),
            matchRepository: StubMatchRepository(matches: []),
            priceWatchRepository: StubPriceWatchRepository(items: [Self.watchItem()]),
            pricingProvider: StubPricingProvider(pricing: nil),
            logger: nil
        ))
        #expect(viewModel.summary.watchAlerts.isEmpty)
        #expect((viewModel.summary.watchlistCount) == 1)
        #expect(!(viewModel.summary.watchlistChecked))
    }

    @Test
    func test_load_missingRepositories_sectionsUnavailable() async {
        let viewModel = HomeDashboardViewModel()
        await viewModel.load(HomeDashboardViewModel.LoadRequest(
            personalEventRepository: nil,
            matchRepository: nil,
            priceWatchRepository: nil,
            pricingProvider: nil,
            logger: nil
        ))
        #expect(viewModel.eventsUnavailable)
        #expect(viewModel.matchesUnavailable)
        #expect(viewModel.watchlistUnavailable)
        #expect(viewModel.summary.upcomingEvents.isEmpty)
        #expect(viewModel.summary.recentMatches.isEmpty)
    }

    private static func watchItem() -> PriceWatchItem {
        PriceWatchItem(
            variantID: "sv01-001_it-IT", cardName: "Watched", setCode: "sv01",
            collectorNumber: "001", language: .appDefault,
            hasStoredPricingSource: true, thresholdEUR: 45
        )
    }

    private static func pricing(low: Double) -> CardPricing {
        CardPricing(
            variantID: "sv01-001_it-IT", language: .appDefault,
            sourceProvider: .tcgDex,
            entries: [CardPriceEntry(
                market: .cardmarket, currencyCode: "EUR", low: low
            )]
        )
    }
}

private struct StubEventRepository: PersonalEventRepository {
    let events: [PersonalEvent]
    func events() async throws -> [PersonalEvent] { events }
    func save(_: PersonalEvent) async throws {}
    func delete(id _: PersonalEvent.ID) async throws {}
}

private struct StubMatchRepository: MatchRecordRepository {
    let storedMatches: [MatchRecord]

    init(matches: [MatchRecord]) { storedMatches = matches }

    func matches() async throws -> [MatchRecord] { storedMatches }
    func match(id _: MatchRecord.ID) async throws -> MatchRecord? { nil }
    func matches(deckID _: Deck.ID) async throws -> [MatchRecord] { storedMatches }
    func matches(in _: ClosedRange<Date>) async throws -> [MatchRecord] { storedMatches }
    func save(_: MatchRecord) async throws {}
    func delete(id _: MatchRecord.ID) async throws {}
}

private struct StubPriceWatchRepository: PriceWatchRepository {
    let items: [PriceWatchItem]
    func watchItems() async throws -> [PriceWatchItem] { items }
    func save(_: PriceWatchItem) async throws {}
    func deleteWatchItem(variantID _: String) async throws {}
}

private struct StubPricingProvider: CardPricingProvider {
    let pricing: CardPricing?

    func cachedPricing(cardID _: String, language _: CardLanguage) async throws -> CardPricing? {
        pricing
    }

    func refreshPricing(cardID _: String, language _: CardLanguage) async throws -> CardPricing? {
        pricing
    }
}
