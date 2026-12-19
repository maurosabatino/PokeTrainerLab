import XCTest
@testable import PokeTrainerLabDomain

final class NormalizeOCRLinesUseCaseTests: XCTestCase {
    func testCleansQuantityConfusionsAndBullets() {
        let output = NormalizeOCRLinesUseCase().execute(recognizedLines: [
            "Pokémon:",
            "• 4x Charmander MEW 4",
            "l Charizard ex OBF 125",
            "Trainer:",
            "4 Rare Candy SVI 191",
            "nota a margine senza senso"
        ])
        XCTAssertEqual(output.candidateLines, [
            "Pokémon:",
            "4 Charmander MEW 4",
            "1 Charizard ex OBF 125",
            "Trainer:",
            "4 Rare Candy SVI 191"
        ])
        XCTAssertEqual(output.unrecognizedLines, ["nota a margine senza senso"])
        let parsed = ParseDeckImportUseCase().execute(text: output.decklistText)
        XCTAssertEqual(parsed.lines.count, 3)
        XCTAssertEqual(parsed.lines[1].quantity, 1)
    }

    func testCardNamesAreNeverRewritten() {
        let output = NormalizeOCRLinesUseCase().execute(recognizedLines: [
            "2 Professor's Research SVI 189"
        ])
        XCTAssertEqual(output.candidateLines, ["2 Professor's Research SVI 189"])
    }
}

extension NormalizeOCRLinesUseCaseTests {
    func testLineAndLengthCapsBoundOCROutput() {
        let many = Array(repeating: "4 Charmander MEW 4", count: 1_000)
        let output = NormalizeOCRLinesUseCase().execute(recognizedLines: many)
        XCTAssertEqual(
            output.candidateLines.count + output.unrecognizedLines.count,
            NormalizeOCRLinesUseCase.maxLines
        )
        let long = NormalizeOCRLinesUseCase().execute(recognizedLines: [
            String(repeating: "x", count: NormalizeOCRLinesUseCase.maxLineCharacters + 100)
        ])
        XCTAssertLessThanOrEqual(
            long.unrecognizedLines.first?.count ?? 0,
            NormalizeOCRLinesUseCase.maxLineCharacters
        )
    }
}
