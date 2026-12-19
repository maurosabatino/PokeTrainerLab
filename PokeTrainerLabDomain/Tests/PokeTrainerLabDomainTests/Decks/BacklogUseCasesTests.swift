import Foundation
import XCTest
@testable import PokeTrainerLabDomain

final class BacklogUseCasesTests: XCTestCase {
    // MARK: - Decklist URL extraction

    func testExtractPlainTextDecklist() {
        let text = "Pokémon: 4\n4 Dreepy TWM 128\nTrainer: 2\n2 Boss's Orders MEG 172"
        XCTAssertEqual(ExtractDecklistTextUseCase().execute(fetchedText: text), text)
    }

    func testExtractPrefersPreBlockOverPageNoise() {
        let html = """
        <html><body><nav>4 Menu items here now</nav>
        <pre>Pokémon: 4
        4 Dreepy TWM 128
        4 Drakloak TWM 129</pre>
        <footer>copyright</footer></body></html>
        """
        let extracted = ExtractDecklistTextUseCase().execute(fetchedText: html)
        XCTAssertTrue(extracted?.contains("4 Dreepy TWM 128") == true)
        XCTAssertFalse(extracted?.contains("Menu") == true)
    }

    func testExtractReturnsNilWhenNoDecklistLines() {
        let html = "<html><body><h1>Rendered by JavaScript</h1></body></html>"
        XCTAssertNil(ExtractDecklistTextUseCase().execute(fetchedText: html))
        XCTAssertNil(ExtractDecklistTextUseCase().execute(fetchedText: "just some prose"))
    }

    func testExtractDecodesEntitiesAndBreaks() {
        let html = "<div>4 Boss&#39;s Orders MEG 172<br>2 Rare Candy MEG 175</div>"
        let extracted = ExtractDecklistTextUseCase().execute(fetchedText: html)
        XCTAssertTrue(extracted?.contains("Boss's Orders") == true)
    }

    // MARK: - Expansion search

    func testFilterCardSetsMatchesNameAbbreviationAndCode() {
        let sets = [
            makeSet(id: "1", code: "sv10", name: "Destined Rivals", abbreviation: "DRI", sortOrder: 10),
            makeSet(id: "2", code: "me01", name: "Mega Evolution", abbreviation: "MEG", sortOrder: 20)
        ]
        let useCase = FilterCardSetsUseCase()
        XCTAssertEqual(useCase.execute(sets: sets, query: "rivals").map(\.id), ["1"])
        XCTAssertEqual(useCase.execute(sets: sets, query: "meg").map(\.id), ["2"])
        XCTAssertEqual(useCase.execute(sets: sets, query: "sv10").map(\.id), ["1"])
        XCTAssertTrue(useCase.execute(sets: sets, query: "  ").isEmpty)
        XCTAssertTrue(useCase.execute(sets: sets, query: "zzz").isEmpty)
    }

    func testFilterCardSetsIndexCapsResultsButCountsEveryMatch() {
        let sets = (0..<4).map {
            makeSet(id: "\($0)", code: "sv\($0)", name: "Pokémon Set \($0)",
                    abbreviation: "PS\($0)", sortOrder: $0)
        }
        let index = FilterCardSetsUseCase.Index(sets: sets)
        // Pre-folded at build time: the unaccented query still matches,
        // the cap keeps the newest sets and the total declares the rest.
        let output = FilterCardSetsUseCase().execute(index: index, query: "pokemon", limit: 2)
        XCTAssertEqual(output?.sets.map(\.id), ["3", "2"])
        XCTAssertEqual(output?.totalCount, 4)
        XCTAssertEqual(output?.isTruncated, true)
        XCTAssertEqual(
            FilterCardSetsUseCase().execute(index: index, query: "  ", limit: 2)?.totalCount, 0
        )
    }

    // MARK: - Competitive relevance

    func testCompetitiveRelevanceUsesMaxCopiesAcrossDecks() {
        let first = Deck(name: "Dragapult", cards: [
            DeckCard(variantID: "a", functionalCardID: "f1", deckLimitID: "dreepy", section: .pokemon, quantity: 4),
            DeckCard(variantID: "b", functionalCardID: "f2", deckLimitID: "boss", section: .trainer, quantity: 2)
        ])
        let second = Deck(name: "Gardevoir", cards: [
            DeckCard(variantID: "c", functionalCardID: "f2", deckLimitID: "boss", section: .trainer, quantity: 3)
        ])
        let relevance = ComputeCompetitiveRelevanceUseCase().execute(decks: [first, second])
        XCTAssertEqual(relevance["dreepy"]?.requiredCopies, 4)
        XCTAssertEqual(relevance["boss"]?.requiredCopies, 3)
        XCTAssertEqual(relevance["boss"]?.deckNames, ["Dragapult", "Gardevoir"])
        XCTAssertNil(relevance["unknown"])
    }

    // MARK: - Rotation notification planner

    func testRotationPlannerRequiresOptInAndRisk() {
        let now = Date(timeIntervalSince1970: 1_767_225_600)
        let planner = RotationNotificationPlanner()
        XCTAssertNil(planner.plan(.init(
            isOptedIn: false, rotatingCardCount: 3, affectedDeckCount: 1, now: now
        )))
        XCTAssertNil(planner.plan(.init(
            isOptedIn: true, rotatingCardCount: 0, affectedDeckCount: 0, now: now
        )))
        let plan = planner.plan(.init(
            isOptedIn: true, rotatingCardCount: 3, affectedDeckCount: 2, now: now
        ))
        XCTAssertEqual(plan?.identifier, RotationNotificationPlanner.identifier)
        XCTAssertEqual(plan?.rotatingCardCount, 3)
        XCTAssertEqual(plan?.fireDate, now.addingTimeInterval(7 * 24 * 60 * 60))
    }

    private func makeSet(
        id: String, code: String, name: String, abbreviation: String, sortOrder: Int
    ) -> CardSet {
        CardSet(
            id: id, code: code, name: name, abbreviation: abbreviation,
            language: .appDefault, recordsCount: 100, seriesID: "s", sortOrder: sortOrder
        )
    }
}
