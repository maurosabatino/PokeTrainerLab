import XCTest
@testable import PokeTrainerLabDomain

final class DeckVariantTests: XCTestCase {
    private let deckID = UUID()
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    private func deck(cards: [(String, Int)]) -> Deck {
        Deck(
            id: deckID,
            name: "Test",
            cards: cards.map { deckLimitID, quantity in
                DeckCard(
                    variantID: "printing-\(deckLimitID)",
                    functionalCardID: "functional-\(deckLimitID)",
                    deckLimitID: deckLimitID,
                    section: .trainer,
                    quantity: quantity
                )
            }
        )
    }

    private func match(variantID: UUID?, outcome: MatchOutcome, wentFirst: Bool? = nil) -> MatchRecord {
        MatchRecord(
            deckID: deckID,
            deckVariantID: variantID,
            opponentArchetype: DeckArchetype(name: "Gardevoir ex"),
            outcome: outcome,
            wentFirst: wentFirst
        )
    }

    func test_entries_aggregateByDeckLimitIDAndHashIsOrderIndependent() {
        let first = deck(cards: [("boss", 2), ("ultra-ball", 4), ("boss", 1)])
        let second = deck(cards: [("ultra-ball", 4), ("boss", 3)])

        XCTAssertEqual(
            DeckVariant.entries(for: first),
            [
                DeckVariantEntry(deckLimitID: "boss", quantity: 3),
                DeckVariantEntry(deckLimitID: "ultra-ball", quantity: 4)
            ]
        )
        XCTAssertEqual(DeckVariant.contentHash(for: first), DeckVariant.contentHash(for: second))
        XCTAssertNotEqual(
            DeckVariant.contentHash(for: first),
            DeckVariant.contentHash(for: deck(cards: [("boss", 4), ("ultra-ball", 4)]))
        )
    }

    func test_diff_reportsAddedAndRemovedCopies() {
        let old = DeckVariant(deckID: deckID, name: "v1", entries: DeckVariant.entries(for: deck(cards: [("boss", 2), ("ultra-ball", 4)])))
        let new = DeckVariant(deckID: deckID, name: "v2", entries: DeckVariant.entries(for: deck(cards: [("boss", 3), ("iono", 2)])))

        XCTAssertEqual(
            new.diff(from: old),
            [
                DeckVariantDiffEntry(deckLimitID: "boss", quantityDelta: 1),
                DeckVariantDiffEntry(deckLimitID: "iono", quantityDelta: 2),
                DeckVariantDiffEntry(deckLimitID: "ultra-ball", quantityDelta: -4)
            ]
        )
    }

    func test_resolve_createsFirstVariantSilently() {
        let resolution = ResolveDeckVariantUseCase().execute(DeckVariantResolutionInput(
            deck: deck(cards: [("boss", 2)]),
            variants: [],
            matchCountsByVariantID: [:],
            now: now
        ))

        guard case .saveSilently(let variant) = resolution else {
            return XCTFail("Expected silent creation, got \(resolution)")
        }
        XCTAssertEqual(variant.name, "v1")
        XCTAssertTrue(variant.isCurrent)
        XCTAssertEqual(variant.createdAt, now)
    }

    func test_resolve_reusesVariantWithSameHashAndUnarchivesIt() {
        let currentDeck = deck(cards: [("boss", 2)])
        var archived = DeckVariant(
            deckID: deckID, name: "v1", entries: DeckVariant.entries(for: currentDeck),
            archivedAt: now, isCurrent: false
        )
        archived.isCurrent = false

        let resolution = ResolveDeckVariantUseCase().execute(DeckVariantResolutionInput(
            deck: currentDeck,
            variants: [archived],
            matchCountsByVariantID: [archived.id: 5],
            now: now
        ))

        guard case .reuse(let variant) = resolution else {
            return XCTFail("Expected reuse, got \(resolution)")
        }
        XCTAssertEqual(variant.id, archived.id)
        XCTAssertTrue(variant.isCurrent)
        XCTAssertNil(variant.archivedAt)
    }

    func test_resolve_updatesSnapshotSilentlyWhenCurrentHasNoMatches() {
        let stored = DeckVariant(
            deckID: deckID, name: "Mia lista", entries: DeckVariant.entries(for: deck(cards: [("boss", 2)]))
        )

        let resolution = ResolveDeckVariantUseCase().execute(DeckVariantResolutionInput(
            deck: deck(cards: [("boss", 3)]),
            variants: [stored],
            matchCountsByVariantID: [stored.id: 0],
            now: now
        ))

        guard case .saveSilently(let variant) = resolution else {
            return XCTFail("Expected silent update, got \(resolution)")
        }
        XCTAssertEqual(variant.id, stored.id)
        XCTAssertEqual(variant.name, "Mia lista")
        XCTAssertEqual(variant.entries, [DeckVariantEntry(deckLimitID: "boss", quantity: 3)])
    }

    func test_resolve_proposesNewVariantWhenCurrentHasMatches() {
        let stored = DeckVariant(
            deckID: deckID, name: "v1", entries: DeckVariant.entries(for: deck(cards: [("boss", 2), ("ultra-ball", 4)]))
        )

        let resolution = ResolveDeckVariantUseCase().execute(DeckVariantResolutionInput(
            deck: deck(cards: [("boss", 3), ("ultra-ball", 4)]),
            variants: [stored],
            matchCountsByVariantID: [stored.id: 7],
            now: now
        ))

        guard case .proposalNeeded(let proposal) = resolution else {
            return XCTFail("Expected proposal, got \(resolution)")
        }
        XCTAssertEqual(proposal.parentVariantID, stored.id)
        XCTAssertEqual(proposal.diff, [DeckVariantDiffEntry(deckLimitID: "boss", quantityDelta: 1)])
        XCTAssertEqual(proposal.suggestedName, "v2 · +1 boss")
        XCTAssertEqual(proposal.makeVariant(createdAt: now).entries.first?.quantity, 3)
    }

    func test_statistics_byVariantAndFirstSecondSplit() {
        let variantA = UUID()
        let variantB = UUID()
        let matches = [
            match(variantID: variantA, outcome: .win, wentFirst: true),
            match(variantID: variantA, outcome: .loss, wentFirst: false),
            match(variantID: variantB, outcome: .win),
            match(variantID: nil, outcome: .win, wentFirst: true)
        ]
        let useCase = ComputeMatchStatisticsUseCase()

        XCTAssertEqual(useCase.byVariant(matches: matches).entries[variantA], MatchStatistics(wins: 1, losses: 1))
        XCTAssertEqual(useCase.byVariant(matches: matches).entries[variantB], MatchStatistics(wins: 1))
        let split = useCase.firstSecondSplit(matches: matches)
        XCTAssertEqual(split.goingFirst, MatchStatistics(wins: 2))
        XCTAssertEqual(split.goingSecond, MatchStatistics(losses: 1))
        XCTAssertEqual(split.unknownCount, 1)
        XCTAssertEqual(useCase.overall(matches: matches).totalMatches, 4)
    }

    func test_wilsonIntervalAndSmallSample() {
        let stats = MatchStatistics(wins: 13, losses: 8)
        let interval = stats.winRateWilsonInterval

        XCTAssertFalse(stats.isSmallSample)
        XCTAssertEqual(interval?.lowerBound ?? 0, 0.408, accuracy: 0.01)
        XCTAssertEqual(interval?.upperBound ?? 0, 0.792, accuracy: 0.01)
        XCTAssertTrue(MatchStatistics(wins: 2, losses: 1).isSmallSample)
        XCTAssertNil(MatchStatistics.empty.winRateWilsonInterval)
    }

    func test_legacyMatchJSONDecodesWithoutVariantFields() throws {
        let json = """
        {"id":"\(UUID().uuidString)","deckID":"\(deckID.uuidString)",
         "opponentArchetype":{"name":"Gardevoir ex"},"outcome":"win",
         "format":"standard","playedAt":1700000000}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let record = try decoder.decode(MatchRecord.self, from: Data(json.utf8))

        XCTAssertNil(record.deckVariantID)
        XCTAssertNil(record.wentFirst)
    }
}
