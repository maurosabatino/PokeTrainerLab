import XCTest
@testable import PokeTrainerLabDomain

final class ParseMatchLogUseCaseTests: XCTestCase {
    func testEnglishExportPreservesSetupActionsAndBothSidesOfEachTurn() {
        let log = """
        Setup
        Alex chose heads.

        Turn # 1 - Alex's Turn
        Alex played Dreepy.
        Turn # 1 - Sam’s Turn
        Sam played Nest Ball.
          • A card was revealed.
        Turn # 2 - Alex's Turn
        Alex took a Prize card.
        """

        let parsed = ParseMatchLogUseCase().execute(log)

        XCTAssertEqual(parsed.setup, ["Alex chose heads."])
        XCTAssertEqual(parsed.turns.map(\.number), [1, 1, 2])
        XCTAssertEqual(parsed.turns.map(\.player), ["Alex", "Sam", "Alex"])
        XCTAssertEqual(parsed.turns[1].actions, ["Sam played Nest Ball.", "• A card was revealed."])
        XCTAssertEqual(parsed.turns[2].actions, ["Alex took a Prize card."])
    }

    func testModernEnglishHeaderAndPrizeEvents() {
        let parsed = ParseMatchLogUseCase().execute("""
        Alex's Turn (Turn 13)
        Alex took 2 Prize cards.
        Sam’s Turn (Turn 14)
        Sam took a Prize card.
        """)
        XCTAssertEqual(parsed.turns.map(\.number), [13, 14])
        XCTAssertEqual(parsed.turns.map(\.prizesTaken), [2, 1])
    }

    func testUnrecognizedExportIsPreservedForPlainTextReview() {
        let parsed = ParseMatchLogUseCase().execute("Turno 1 — Alex\r\nAlex gioca una carta.")
        XCTAssertTrue(parsed.turns.isEmpty)
        XCTAssertEqual(parsed.setup, ["Turno 1 — Alex", "Alex gioca una carta."])
    }
}
