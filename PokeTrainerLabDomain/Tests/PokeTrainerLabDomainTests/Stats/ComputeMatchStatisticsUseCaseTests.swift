import XCTest
@testable import PokeTrainerLabDomain

final class ComputeMatchStatisticsUseCaseTests: XCTestCase {

    private let useCase = ComputeMatchStatisticsUseCase()

    private func match(
        deckID: Deck.ID? = nil,
        archetype: String = "X",
        outcome: MatchOutcome,
        event: String? = nil,
        format: DeckFormat = .standard
    ) -> MatchRecord {
        MatchRecord(
            deckID: deckID,
            opponentArchetype: DeckArchetype(name: archetype),
            outcome: outcome,
            event: event,
            format: format
        )
    }

    func test_overall_aggregatesWinsLossesTies() {
        let matches = [
            match(outcome: .win),
            match(outcome: .win),
            match(outcome: .loss),
            match(outcome: .tie)
        ]
        let stats = useCase.overall(matches: matches)
        XCTAssertEqual(stats.wins, 2)
        XCTAssertEqual(stats.losses, 1)
        XCTAssertEqual(stats.ties, 1)
        XCTAssertEqual(stats.winRate, (2.0 + 0.5) / 4.0, accuracy: 0.0001)
    }

    func test_byDeck_skipsMatchesWithoutDeckID() {
        let deckA = UUID(), deckB = UUID()
        let matches = [
            match(deckID: deckA, outcome: .win),
            match(deckID: deckA, outcome: .loss),
            match(deckID: deckB, outcome: .win),
            match(deckID: nil, outcome: .win)
        ]
        let grouped = useCase.byDeck(matches: matches)
        XCTAssertEqual(grouped.entries[deckA]?.wins, 1)
        XCTAssertEqual(grouped.entries[deckA]?.losses, 1)
        XCTAssertEqual(grouped.entries[deckB]?.wins, 1)
        XCTAssertNil(grouped.entries.first(where: { $0.value.wins == 0 && $0.value.losses == 0 })?.value)
    }

    func test_byOpponentArchetype_groupsByName() {
        let matches = [
            match(archetype: "Charizard", outcome: .win),
            match(archetype: "Charizard", outcome: .tie),
            match(archetype: "Gardevoir", outcome: .loss)
        ]
        let grouped = useCase.byOpponentArchetype(matches: matches)
        XCTAssertEqual(grouped.entries[DeckArchetype(name: "Charizard")]?.totalMatches, 2)
        XCTAssertEqual(grouped.entries[DeckArchetype(name: "Gardevoir")]?.losses, 1)
    }

    func test_byEvent_ignoresEmptyEvent() {
        let matches = [
            match(outcome: .win, event: ""),
            match(outcome: .win, event: "Cup1"),
            match(outcome: .loss, event: "Cup1")
        ]
        let grouped = useCase.byEvent(matches: matches)
        XCTAssertEqual(grouped.entries.count, 1)
        XCTAssertEqual(grouped.entries["Cup1"]?.totalMatches, 2)
    }

    func test_archetypeAndEventGroupsMergeCapitalizationAndWhitespace() {
        let matches = [
            match(archetype: "Gardevoir ex", outcome: .win, event: "League Cup"),
            match(archetype: " GARDEVOIR EX ", outcome: .tie, event: " league cup ")
        ]

        XCTAssertEqual(
            useCase.byOpponentArchetype(matches: matches).entries,
            [DeckArchetype(name: "Gardevoir ex"): MatchStatistics(wins: 1, ties: 1)]
        )
        XCTAssertEqual(useCase.byEvent(matches: matches).entries, ["League Cup": MatchStatistics(wins: 1, ties: 1)])
    }

    func test_byFormat_groups() {
        let matches = [
            match(outcome: .win, format: .standard),
            match(outcome: .win, format: .expanded),
            match(outcome: .loss, format: .standard)
        ]
        let grouped = useCase.byFormat(matches: matches)
        XCTAssertEqual(grouped.entries[.standard]?.totalMatches, 2)
        XCTAssertEqual(grouped.entries[.expanded]?.totalMatches, 1)
        XCTAssertEqual(grouped.overall.totalMatches, 3)
    }

    func test_emptyStats_returnZeroWinRate() {
        XCTAssertEqual(MatchStatistics.empty.winRate, 0)
    }
}
