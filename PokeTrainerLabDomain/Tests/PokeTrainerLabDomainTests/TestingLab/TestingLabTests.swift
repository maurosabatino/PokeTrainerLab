import Foundation
import XCTest
@testable import PokeTrainerLabDomain

final class TestingLabTests: XCTestCase {
    private let deckID = UUID()

    private func match(
        outcome: MatchOutcome, variantID: UUID?, archetype: String,
        battleLog: String? = nil, notes: String? = nil
    ) -> MatchRecord {
        MatchRecord(
            deckID: deckID, deckVariantID: variantID,
            opponentArchetype: DeckArchetype(name: archetype), outcome: outcome,
            event: "Secret League Night", notes: notes, battleLog: battleLog
        )
    }

    // MARK: - Gauntlet

    func testGauntletCoverageCountsOnlyExactVariantAndOrdersByPriority() {
        let variantID = UUID()
        let otherVariantID = UUID()
        let targets = [
            GauntletTarget(
                deckID: deckID, archetypeName: "Charizard ex", targetGames: 5,
                metaSharePercent: 20, source: .meta
            ),
            GauntletTarget(
                deckID: deckID, archetypeName: "Gardevoir ex", targetGames: 5,
                metaSharePercent: 5, source: .meta
            ),
            GauntletTarget(deckID: deckID, archetypeName: "Dragapult ex", targetGames: 2)
        ]
        let matches = [
            match(outcome: .win, variantID: variantID, archetype: "charizard EX"),
            match(outcome: .loss, variantID: variantID, archetype: "Charizard ex"),
            // Older variant: must not count toward this variant's coverage.
            match(outcome: .win, variantID: otherVariantID, archetype: "Charizard ex"),
            match(outcome: .win, variantID: variantID, archetype: "Dragapult ex"),
            match(outcome: .tie, variantID: variantID, archetype: "Dragapult ex")
        ]
        let coverage = ComputeGauntletCoverageUseCase().execute(
            targets: targets, matches: matches, deckID: deckID, variantID: variantID
        )
        XCTAssertEqual(coverage.map(\.target.archetypeName), [
            "Charizard ex", "Gardevoir ex", "Dragapult ex"
        ])
        XCTAssertEqual(coverage[0].playedGames, 2)
        XCTAssertEqual(coverage[0].remainingGames, 3)
        XCTAssertEqual(coverage[0].record, MatchStatistics(wins: 1, losses: 1, ties: 0))
        XCTAssertFalse(coverage[0].isCovered)
        XCTAssertTrue(coverage[2].isCovered)
        XCTAssertEqual(coverage[2].priorityScore, 0)
        XCTAssertEqual(coverage[2].coverageFraction, 1)
    }

    func testGauntletTargetClampsAndSanitizes() {
        let target = GauntletTarget(
            deckID: deckID, archetypeName: "  Lugia VSTAR ", targetGames: 500,
            metaSharePercent: 140
        )
        XCTAssertEqual(target.archetypeName, "Lugia VSTAR")
        XCTAssertEqual(target.targetGames, GauntletTarget.targetGamesRange.upperBound)
        XCTAssertEqual(target.metaSharePercent, 100)
    }

    // MARK: - Diff vs meta

    func testMetaDiffInclusionDeviationsAndDeclaredSample() {
        let descriptor = MetaSampleDescriptor(
            format: .standard,
            windowStart: Date(timeIntervalSince1970: 0),
            windowEnd: Date(timeIntervalSince1970: 86_400),
            eventCount: 4, sampledPlayers: 400
        )
        func list(_ entries: [(String, DeckSection, Int)]) -> MetaPublishedList {
            MetaPublishedList(
                archetypeName: "Charizard ex",
                entries: entries.map {
                    MetaListEntry(cardName: $0.0, section: $0.1, quantity: $0.2)
                }
            )
        }
        let lists = [
            list([("Charizard ex", .pokemon, 3), ("Boss's Orders", .trainer, 2),
                  ("Rare Candy", .trainer, 4)]),
            list([("Charizard ex", .pokemon, 2), ("Boss's Orders", .trainer, 3)]),
            list([("Charizard ex", .pokemon, 3), ("Iono", .trainer, 4)]),
            MetaPublishedList(archetypeName: "Gardevoir ex", entries: [
                MetaListEntry(cardName: "Gardevoir ex", section: .pokemon, quantity: 3)
            ]),
            MetaPublishedList(archetypeName: "Charizard ex", entries: [])
        ]
        let variant = [
            DeckVariantEntry(deckLimitID: "decklimit_pokemon_charizard-ex", quantity: 3),
            DeckVariantEntry(deckLimitID: "decklimit_trainer_boss's-orders", quantity: 2),
            DeckVariantEntry(deckLimitID: "decklimit_trainer_counter-catcher", quantity: 1)
        ]
        let diff = ComputeMetaDeckDiffUseCase().execute(
            variantEntries: variant, archetypeName: "charizard ex",
            publishedLists: lists, descriptor: descriptor
        )
        XCTAssertEqual(diff.sampleLists, 3)
        XCTAssertEqual(diff.excludedLists, 2)
        XCTAssertTrue(diff.isSmallSample)
        XCTAssertEqual(diff.descriptor.sampledPlayers, 400)

        let charizard = diff.rows.first { $0.cardName == "Charizard ex" }
        XCTAssertEqual(charizard?.classification, .shared)
        XCTAssertEqual(charizard?.inclusionRate, 1)
        XCTAssertEqual(charizard?.fieldMinCopies, 2)
        XCTAssertEqual(charizard?.fieldMaxCopies, 3)

        let boss = diff.rows.first { $0.cardName == "Boss's Orders" }
        XCTAssertEqual(boss?.classification, .shared)
        XCTAssertEqual(boss?.listsIncluding, 2)
        XCTAssertEqual(boss?.variantQuantity, 2)

        let fieldOnly = diff.rows(classification: .fieldOnly).map(\.cardName)
        XCTAssertEqual(Set(fieldOnly), ["Rare Candy", "Iono"])
        let variantOnly = diff.rows(classification: .variantOnly)
        XCTAssertEqual(variantOnly.map(\.cardName), ["Counter Catcher"])
        XCTAssertEqual(variantOnly.first?.listsIncluding, 0)
    }

    func testMetaDiffWithNoUsableListsDeclaresZeroSample() {
        let diff = ComputeMetaDeckDiffUseCase().execute(
            variantEntries: [
                DeckVariantEntry(deckLimitID: "decklimit_pokemon_dreepy", quantity: 4)
            ],
            archetypeName: "Dragapult ex",
            publishedLists: [],
            descriptor: MetaSampleDescriptor(
                format: .expanded, windowStart: Date(), windowEnd: Date(),
                eventCount: 0, sampledPlayers: 0
            )
        )
        XCTAssertEqual(diff.sampleLists, 0)
        XCTAssertEqual(diff.rows.first?.classification, .variantOnly)
        XCTAssertEqual(diff.rows.first?.inclusionRate, 0)
    }

    // MARK: - AI game review

    private var syntheticLog: String {
        """
        Setup
        Mauro99 drew 7 cards for the opening hand.
        - 7 drawn cards.
          • Dreepy, Nest Ball, Buddy-Buddy Poffin, Rare Candy, Dragapult ex, Basic Psychic Energy, Iono
        Mauro99 played Dreepy to the Active Spot.
        Rival took a mulligan.
        Rival played Charmander to the Active Spot.
        Mauro99 decided to go first.
        Mauro99's Turn
        Mauro99 played Buddy-Buddy Poffin.
        Rival's Turn
        Rival attached Basic Fire Energy to Charmander.
        Mauro99's Turn
        Mauro99's Dragapult ex used Phantom Dive.
        Mauro99 took a Prize card.
        Rival conceded.
        """
    }

    func testGameReviewPayloadIsMinimizedAndSeparatesFacts() throws {
        let record = match(
            outcome: .win, variantID: UUID(), archetype: "Charizard ex",
            battleLog: syntheticLog, notes: "Rival is Marco from league"
        )
        let prompt = try BuildGameReviewPromptUseCase().execute(
            match: record, languageCode: "it"
        )
        // Player names and personal fields never enter the payload.
        // "Nest Ball" appears only in the opening hand: minimized out.
        for forbidden in ["Mauro99", "Rival", "Marco", "Secret League", "Nest Ball"] {
            XCTAssertFalse(prompt.previewText.contains(forbidden), forbidden)
        }
        XCTAssertTrue(prompt.userPrompt.contains("LOG FACTS"))
        XCTAssertTrue(prompt.userPrompt.contains("TURN TRANSCRIPT"))
        XCTAssertTrue(prompt.userPrompt.contains("You"))
        XCTAssertTrue(prompt.userPrompt.contains("Opponent"))
        XCTAssertTrue(prompt.systemPrompt.contains("FACTS:"))
        XCTAssertTrue(prompt.systemPrompt.contains("INFERENCES:"))
        XCTAssertTrue(prompt.systemPrompt.contains("TEST NEXT:"))
    }

    func testGameReviewRefusesUnrecognizedLog() {
        let record = match(
            outcome: .loss, variantID: nil, archetype: "Charizard ex",
            battleLog: "some free text with no turns at all"
        )
        XCTAssertThrowsError(
            try BuildGameReviewPromptUseCase().execute(match: record, languageCode: "en")
        ) { error in
            XCTAssertEqual(error as? GameReviewPromptError, .unrecognizedLog)
        }
        let noLog = match(outcome: .loss, variantID: nil, archetype: "Charizard ex")
        XCTAssertThrowsError(
            try BuildGameReviewPromptUseCase().execute(match: noLog, languageCode: "en")
        )
    }

    func testGameReviewSectionsKeepUnmarkedTextOutOfFacts() {
        let sections = BuildGameReviewPromptUseCase.parseSections(
            """
            Opening remark without a marker.
            FACTS:
            You took the first Prize.
            INFERENCES:
            The Poffin line was probably better.
            TEST NEXT:
            Test going second.
            """
        )
        XCTAssertEqual(sections.facts, "You took the first Prize.")
        XCTAssertTrue(sections.inferences.contains("Opening remark"))
        XCTAssertTrue(sections.inferences.contains("probably better"))
        XCTAssertEqual(sections.testNext, "Test going second.")

        let unmarked = BuildGameReviewPromptUseCase.parseSections("Just prose.")
        XCTAssertTrue(unmarked.facts.isEmpty)
        XCTAssertEqual(unmarked.inferences, "Just prose.")
    }
}
