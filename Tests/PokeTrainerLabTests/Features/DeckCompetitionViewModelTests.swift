import Foundation
import PokeTrainerLabData
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLab

@Suite(.serialized)
final class DeckCompetitionViewModelTests {
    @MainActor
    @Test
    func testMatchEditsRefreshStatisticsAndReloadFromArchive() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }

        let deck = Deck(name: "Tracked deck")
        let repository = FileMatchRepository(fileURL: directory.appendingPathComponent("competition.json"))
        let model = DeckCompetitionViewModel(deckID: deck.id, matchRepository: repository, matchupRepository: repository, logger: nil)
        let opponent = DeckArchetype(name: "Gardevoir ex")
        let record = MatchRecord(deckID: deck.id, opponentArchetype: opponent, outcome: .loss, event: "League Cup")

        await model.load()
        let created = await model.save(record)
        #expect(created)
        #expect((model.statistics) == MatchStatistics(losses: 1))

        let edited = MatchRecord(
            id: record.id, deckID: deck.id, opponentArchetype: opponent, outcome: .tie, event: "League Cup"
        )
        let saved = await model.save(edited)
        #expect(saved)
        #expect((model.statistics.winRate) == 0.5)
        #expect((model.byArchetype.first?.stats.ties) == 1)
        #expect((model.byEvent.first?.name) == "League Cup")

        await model.load()
        #expect((model.matches) == [edited])
        await model.delete(edited)
        #expect((model.statistics) == .empty)
    }

    @MainActor
    @Test
    func testVariantLifecycleMigratesLegacyMatchesAndProposesNewVariant() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = FileMatchRepository(fileURL: directory.appendingPathComponent("competition.json"))

        let deckID = UUID()
        func makeDeck(bossCopies: Int) -> Deck {
            Deck(
                id: deckID,
                name: "Tracked deck",
                cards: [DeckCard(
                    variantID: "boss-printing", functionalCardID: "boss-functional",
                    deckLimitID: "boss", section: .trainer, quantity: bossCopies
                )]
            )
        }
        let deck = makeDeck(bossCopies: 2)
        let legacy = MatchRecord(
            deckID: deck.id, opponentArchetype: DeckArchetype(name: "Gardevoir ex"), outcome: .win
        )
        try await repository.save(legacy)

        let model = DeckCompetitionViewModel(
            deck: deck, matchRepository: repository, matchupRepository: repository,
            variantRepository: repository, logger: nil
        )
        await model.load()

        #expect((model.variants.count) == 1)
        #expect((model.selectedVariant?.name) == "v1")
        #expect((model.matches.first?.deckVariantID) == (model.selectedVariant?.id))
        #expect((model.selectedVariantStatistics) == MatchStatistics(wins: 1))
        #expect((model.pendingProposal) == nil)

        // List changed after a recorded match: proposal, no silent mutation.
        let changedModel = DeckCompetitionViewModel(
            deck: makeDeck(bossCopies: 3), matchRepository: repository,
            matchupRepository: repository, variantRepository: repository, logger: nil
        )
        await changedModel.load()
        #expect((changedModel.variants.count) == 1)
        #expect((changedModel.pendingProposal?.suggestedName) == "v2 · +1 boss")
        #expect((changedModel.selectedVariantStatistics) == MatchStatistics(wins: 1))

        let created = await changedModel.confirmProposal()
        #expect((created?.name) == "v2 · +1 boss")
        #expect((changedModel.variants.count) == 2)
        #expect((changedModel.selectedVariantStatistics) == .empty)
        #expect((changedModel.statistics) == MatchStatistics(wins: 1))

        let recorded = await changedModel.save(MatchRecord(
            deckID: deck.id, opponentArchetype: DeckArchetype(name: "Charizard ex"),
            outcome: .loss, wentFirst: false
        ))
        #expect(recorded)
        #expect((changedModel.selectedVariantStatistics) == MatchStatistics(losses: 1))
        #expect((changedModel.selectedVariantFirstSecond.goingSecond) == MatchStatistics(losses: 1))
        #expect((changedModel.globalStatistics) == MatchStatistics(wins: 1, losses: 1))
    }
}
