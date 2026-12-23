import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class TestingLabTests {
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

    @Test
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
        #expect((coverage.map(\.target.archetypeName)) == [
            "Charizard ex", "Gardevoir ex", "Dragapult ex"
        ])
        #expect((coverage[0].playedGames) == 2)
        #expect((coverage[0].remainingGames) == 3)
        #expect((coverage[0].record) == MatchStatistics(wins: 1, losses: 1, ties: 0))
        #expect(!(coverage[0].isCovered))
        #expect(coverage[2].isCovered)
        #expect((coverage[2].priorityScore) == 0)
        #expect((coverage[2].coverageFraction) == 1)
    }

    @Test
    func testGauntletTargetClampsAndSanitizes() {
        let target = GauntletTarget(
            deckID: deckID, archetypeName: "  Lugia VSTAR ", targetGames: 500,
            metaSharePercent: 140
        )
        #expect((target.archetypeName) == "Lugia VSTAR")
        #expect((target.targetGames) == (GauntletTarget.targetGamesRange.upperBound))
        #expect((target.metaSharePercent) == 100)
    }

    // MARK: - Diff vs meta

    @Test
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
        #expect((diff.sampleLists) == 3)
        #expect((diff.excludedLists) == 2)
        #expect(diff.isSmallSample)
        #expect((diff.descriptor.sampledPlayers) == 400)

        let charizard = diff.rows.first { $0.cardName == "Charizard ex" }
        #expect((charizard?.classification) == .shared)
        #expect((charizard?.inclusionRate) == 1)
        #expect((charizard?.fieldMinCopies) == 2)
        #expect((charizard?.fieldMaxCopies) == 3)

        let boss = diff.rows.first { $0.cardName == "Boss's Orders" }
        #expect((boss?.classification) == .shared)
        #expect((boss?.listsIncluding) == 2)
        #expect((boss?.variantQuantity) == 2)

        let fieldOnly = diff.rows(classification: .fieldOnly).map(\.cardName)
        #expect(Set(fieldOnly) == ["Rare Candy", "Iono"])
        let variantOnly = diff.rows(classification: .variantOnly)
        #expect((variantOnly.map(\.cardName)) == ["Counter Catcher"])
        #expect((variantOnly.first?.listsIncluding) == 0)
    }

    @Test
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
        #expect((diff.sampleLists) == 0)
        #expect((diff.rows.first?.classification) == .variantOnly)
        #expect((diff.rows.first?.inclusionRate) == 0)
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

    @Test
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
            #expect(!(prompt.previewText.contains(forbidden)), Comment(rawValue: forbidden))
        }
        #expect(prompt.userPrompt.contains("LOG FACTS"))
        #expect(prompt.userPrompt.contains("TURN TRANSCRIPT"))
        #expect(prompt.userPrompt.contains("You"))
        #expect(prompt.userPrompt.contains("Opponent"))
        #expect(prompt.systemPrompt.contains("FACTS:"))
        #expect(prompt.systemPrompt.contains("INFERENCES:"))
        #expect(prompt.systemPrompt.contains("TEST NEXT:"))
    }

    @Test
    func testGameReviewRefusesUnrecognizedLog() {
        let record = match(
            outcome: .loss, variantID: nil, archetype: "Charizard ex",
            battleLog: "some free text with no turns at all"
        )
        #expect() { _ = try BuildGameReviewPromptUseCase().execute(match: record, languageCode: "en") } throws: { error in
            #expect((error as? GameReviewPromptError) == .unrecognizedLog)
            return true
        }
        let noLog = match(outcome: .loss, variantID: nil, archetype: "Charizard ex")
        #expect(throws: (any Error).self) { _ = try BuildGameReviewPromptUseCase().execute(match: noLog, languageCode: "en") }
    }

    @Test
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
        #expect((sections.facts) == "You took the first Prize.")
        #expect(sections.inferences.contains("Opening remark"))
        #expect(sections.inferences.contains("probably better"))
        #expect((sections.testNext) == "Test going second.")

        let unmarked = BuildGameReviewPromptUseCase.parseSections("Just prose.")
        #expect(unmarked.facts.isEmpty)
        #expect((unmarked.inferences) == "Just prose.")
    }
}
