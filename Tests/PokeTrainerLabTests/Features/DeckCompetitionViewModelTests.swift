import Foundation
import PokeTrainerLabData
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

final class DeckCompetitionViewModelTests: XCTestCase {
    @MainActor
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
        XCTAssertTrue(created)
        XCTAssertEqual(model.statistics, MatchStatistics(losses: 1))

        let edited = MatchRecord(
            id: record.id, deckID: deck.id, opponentArchetype: opponent, outcome: .tie, event: "League Cup"
        )
        let saved = await model.save(edited)
        XCTAssertTrue(saved)
        XCTAssertEqual(model.statistics.winRate, 0.5)
        XCTAssertEqual(model.byArchetype.first?.stats.ties, 1)
        XCTAssertEqual(model.byEvent.first?.name, "League Cup")

        await model.load()
        XCTAssertEqual(model.matches, [edited])
        await model.delete(edited)
        XCTAssertEqual(model.statistics, .empty)
    }

    @MainActor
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

        XCTAssertEqual(model.variants.count, 1)
        XCTAssertEqual(model.selectedVariant?.name, "v1")
        XCTAssertEqual(model.matches.first?.deckVariantID, model.selectedVariant?.id)
        XCTAssertEqual(model.selectedVariantStatistics, MatchStatistics(wins: 1))
        XCTAssertNil(model.pendingProposal)

        // List changed after a recorded match: proposal, no silent mutation.
        let changedModel = DeckCompetitionViewModel(
            deck: makeDeck(bossCopies: 3), matchRepository: repository,
            matchupRepository: repository, variantRepository: repository, logger: nil
        )
        await changedModel.load()
        XCTAssertEqual(changedModel.variants.count, 1)
        XCTAssertEqual(changedModel.pendingProposal?.suggestedName, "v2 · +1 boss")
        XCTAssertEqual(changedModel.selectedVariantStatistics, MatchStatistics(wins: 1))

        let created = await changedModel.confirmProposal()
        XCTAssertEqual(created?.name, "v2 · +1 boss")
        XCTAssertEqual(changedModel.variants.count, 2)
        XCTAssertEqual(changedModel.selectedVariantStatistics, .empty)
        XCTAssertEqual(changedModel.statistics, MatchStatistics(wins: 1))

        let recorded = await changedModel.save(MatchRecord(
            deckID: deck.id, opponentArchetype: DeckArchetype(name: "Charizard ex"),
            outcome: .loss, wentFirst: false
        ))
        XCTAssertTrue(recorded)
        XCTAssertEqual(changedModel.selectedVariantStatistics, MatchStatistics(losses: 1))
        XCTAssertEqual(changedModel.selectedVariantFirstSecond.goingSecond, MatchStatistics(losses: 1))
        XCTAssertEqual(changedModel.globalStatistics, MatchStatistics(wins: 1, losses: 1))
    }
}
