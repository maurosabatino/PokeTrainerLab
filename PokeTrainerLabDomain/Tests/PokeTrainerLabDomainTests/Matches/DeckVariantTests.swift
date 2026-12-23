import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class DeckVariantTests {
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

    @Test
    func test_entries_aggregateByDeckLimitIDAndHashIsOrderIndependent() {
        let first = deck(cards: [("boss", 2), ("ultra-ball", 4), ("boss", 1)])
        let second = deck(cards: [("ultra-ball", 4), ("boss", 3)])

        #expect((DeckVariant.entries(for: first)) == [
            DeckVariantEntry(deckLimitID: "boss", quantity: 3),
            DeckVariantEntry(deckLimitID: "ultra-ball", quantity: 4)
        ])
        #expect((DeckVariant.contentHash(for: first)) == (DeckVariant.contentHash(for: second)))
        #expect((DeckVariant.contentHash(for: first)) != (DeckVariant.contentHash(for: deck(cards: [("boss", 4), ("ultra-ball", 4)]))))
    }

    @Test
    func test_diff_reportsAddedAndRemovedCopies() {
        let old = DeckVariant(deckID: deckID, name: "v1", entries: DeckVariant.entries(for: deck(cards: [("boss", 2), ("ultra-ball", 4)])))
        let new = DeckVariant(deckID: deckID, name: "v2", entries: DeckVariant.entries(for: deck(cards: [("boss", 3), ("iono", 2)])))

        #expect((new.diff(from: old)) == [
            DeckVariantDiffEntry(deckLimitID: "boss", quantityDelta: 1),
            DeckVariantDiffEntry(deckLimitID: "iono", quantityDelta: 2),
            DeckVariantDiffEntry(deckLimitID: "ultra-ball", quantityDelta: -4)
        ])
    }

    @Test
    func test_resolve_createsFirstVariantSilently() {
        let resolution = ResolveDeckVariantUseCase().execute(DeckVariantResolutionInput(
            deck: deck(cards: [("boss", 2)]),
            variants: [],
            matchCountsByVariantID: [:],
            now: now
        ))

        guard case .saveSilently(let variant) = resolution else {
            Issue.record(Comment(rawValue: "Expected silent creation, got \(resolution)"))
            return
        }
        #expect((variant.name) == "v1")
        #expect(variant.isCurrent)
        #expect((variant.createdAt) == now)
    }

    @Test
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
            Issue.record(Comment(rawValue: "Expected reuse, got \(resolution)"))
            return
        }
        #expect((variant.id) == (archived.id))
        #expect(variant.isCurrent)
        #expect((variant.archivedAt) == nil)
    }

    @Test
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
            Issue.record(Comment(rawValue: "Expected silent update, got \(resolution)"))
            return
        }
        #expect((variant.id) == (stored.id))
        #expect((variant.name) == "Mia lista")
        #expect((variant.entries) == [DeckVariantEntry(deckLimitID: "boss", quantity: 3)])
    }

    @Test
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
            Issue.record(Comment(rawValue: "Expected proposal, got \(resolution)"))
            return
        }
        #expect((proposal.parentVariantID) == (stored.id))
        #expect((proposal.diff) == [DeckVariantDiffEntry(deckLimitID: "boss", quantityDelta: 1)])
        #expect((proposal.suggestedName) == "v2 · +1 boss")
        #expect((proposal.makeVariant(createdAt: now).entries.first?.quantity) == 3)
    }

    @Test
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

        #expect((useCase.byVariant(matches: matches).entries[variantA]) == MatchStatistics(wins: 1, losses: 1))
        #expect((useCase.byVariant(matches: matches).entries[variantB]) == MatchStatistics(wins: 1))
        let split = useCase.firstSecondSplit(matches: matches)
        #expect((split.goingFirst) == MatchStatistics(wins: 2))
        #expect((split.goingSecond) == MatchStatistics(losses: 1))
        #expect((split.unknownCount) == 1)
        #expect((useCase.overall(matches: matches).totalMatches) == 4)
    }

    @Test
    func test_wilsonIntervalAndSmallSample() {
        let stats = MatchStatistics(wins: 13, losses: 8)
        let interval = stats.winRateWilsonInterval

        #expect(!(stats.isSmallSample))
        #expect(isApproximatelyEqual(interval?.lowerBound ?? 0, 0.408, accuracy: 0.01))
        #expect(isApproximatelyEqual(interval?.upperBound ?? 0, 0.792, accuracy: 0.01))
        #expect(MatchStatistics(wins: 2, losses: 1).isSmallSample)
        #expect((MatchStatistics.empty.winRateWilsonInterval) == nil)
    }

    @Test
    func test_legacyMatchJSONDecodesWithoutVariantFields() throws {
        let json = """
        {"id":"\(UUID().uuidString)","deckID":"\(deckID.uuidString)",
         "opponentArchetype":{"name":"Gardevoir ex"},"outcome":"win",
         "format":"standard","playedAt":1700000000}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let record = try decoder.decode(MatchRecord.self, from: Data(json.utf8))

        #expect((record.deckVariantID) == nil)
        #expect((record.wentFirst) == nil)
    }
}
