import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

final class ProfileDashboardTests: XCTestCase {
    func test_builder_aggregatesRealData() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let deckA = Deck(name: "A", cards: [
            deckCard(deckLimitID: "boss", quantity: 4),
            deckCard(deckLimitID: "energy", quantity: 10)
        ])
        let deckB = Deck(name: "B", cards: [
            deckCard(deckLimitID: "boss", quantity: 2)
        ])
        let dashboard = ProfileDashboardBuilder.build(ProfileDashboardInput(
            decks: [deckA, deckB],
            matches: [
                match(outcome: .win), match(outcome: .win),
                match(outcome: .loss), match(outcome: .tie)
            ],
            ownedPrintings: 78,
            totalPrintings: 100,
            ownedCopiesByDeckLimitID: ["boss": 3, "energy": 12],
            watchlistCount: 5,
            watchlistBelowThreshold: 2,
            events: [
                PersonalEvent(title: "Passata", startsAt: now.addingTimeInterval(-3600)),
                PersonalEvent(title: "Lega", startsAt: now.addingTimeInterval(7200)),
                PersonalEvent(title: "Torneo", startsAt: now.addingTimeInterval(3600))
            ],
            ownerships: [
                CardOwnership(variantID: "boss_it-IT", copiesCount: 3),
                CardOwnership(variantID: "unpriced_it-IT", copiesCount: 2)
            ],
            pricing: [
                CardPricing(
                    variantID: "boss_it-IT", language: .appDefault,
                    sourceProvider: .tcgDex,
                    entries: [CardPriceEntry(
                        market: .cardmarket, currencyCode: "EUR",
                        low: 1, average: 2, trend: 3
                    )]
                )
            ],
            now: now
        ))

        XCTAssertEqual(dashboard.deckCount, 2)
        XCTAssertEqual(dashboard.wins, 2)
        XCTAssertEqual(dashboard.losses, 1)
        XCTAssertEqual(dashboard.ties, 1)
        XCTAssertEqual(dashboard.winRate, 0.5)
        XCTAssertEqual(dashboard.collectionProgress, 0.78, accuracy: 0.0001)
        // Max required by one deck (4 Boss), not the sum across decks.
        XCTAssertEqual(dashboard.missingCopies, 1)
        XCTAssertEqual(dashboard.watchlistBelowThreshold, 2)
        XCTAssertEqual(dashboard.nextEvent?.title, "Torneo")
        // Trend price only, priced copies declared separately.
        XCTAssertEqual(dashboard.estimatedValueEUR, 9, accuracy: 0.0001)
        XCTAssertEqual(dashboard.pricedOwnedCopies, 3)
        XCTAssertEqual(dashboard.totalOwnedCopies, 5)
    }

    func test_builder_emptyDataHasNoInventedNumbers() {
        let dashboard = ProfileDashboardBuilder.build(ProfileDashboardInput(
            decks: [], matches: [], ownedPrintings: 0, totalPrintings: 0,
            ownedCopiesByDeckLimitID: [:], watchlistCount: 0,
            watchlistBelowThreshold: 0, events: [], ownerships: [],
            pricing: [], now: Date(timeIntervalSince1970: 0)
        ))
        XCTAssertNil(dashboard.winRate)
        XCTAssertEqual(dashboard.collectionProgress, 0)
        XCTAssertEqual(dashboard.missingCopies, 0)
        XCTAssertNil(dashboard.nextEvent)
        XCTAssertEqual(dashboard.estimatedValueEUR, 0)
    }

    func test_userProfile_decodesLegacyWithoutDisplayName() throws {
        let json = """
        {"cardLanguage":{"identifier":"it-IT"},"appLanguage":"it","competitiveFormat":"standard"}
        """
        let profile = try JSONDecoder().decode(
            UserProfile.self, from: Data(json.utf8)
        )
        XCTAssertEqual(profile.displayName, "")
        XCTAssertEqual(profile.competitiveFormat, .standard)
    }

    private func deckCard(deckLimitID: String, quantity: Int) -> DeckCard {
        DeckCard(
            variantID: "\(deckLimitID)_it-IT",
            functionalCardID: deckLimitID,
            deckLimitID: deckLimitID,
            section: .trainer,
            quantity: quantity
        )
    }

    private func match(outcome: MatchOutcome) -> MatchRecord {
        MatchRecord(
            deckID: nil,
            opponentArchetype: DeckArchetype(name: "Test"),
            outcome: outcome
        )
    }
}
