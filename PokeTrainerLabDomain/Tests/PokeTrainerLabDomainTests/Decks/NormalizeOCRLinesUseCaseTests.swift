import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class NormalizeOCRLinesUseCaseTests {
    @Test
    func testCleansQuantityConfusionsAndBullets() {
        let output = NormalizeOCRLinesUseCase().execute(recognizedLines: [
            "Pokémon:",
            "• 4x Charmander MEW 4",
            "l Charizard ex OBF 125",
            "Trainer:",
            "4 Rare Candy SVI 191",
            "nota a margine senza senso"
        ])
        #expect((output.candidateLines) == [
            "Pokémon:",
            "4 Charmander MEW 4",
            "1 Charizard ex OBF 125",
            "Trainer:",
            "4 Rare Candy SVI 191"
        ])
        #expect((output.unrecognizedLines) == ["nota a margine senza senso"])
        let parsed = ParseDeckImportUseCase().execute(text: output.decklistText)
        #expect((parsed.lines.count) == 3)
        #expect((parsed.lines[1].quantity) == 1)
    }

    @Test
    func testCardNamesAreNeverRewritten() {
        let output = NormalizeOCRLinesUseCase().execute(recognizedLines: [
            "2 Professor's Research SVI 189"
        ])
        #expect((output.candidateLines) == ["2 Professor's Research SVI 189"])
    }
}

extension NormalizeOCRLinesUseCaseTests {
    @Test
    func testLineAndLengthCapsBoundOCROutput() {
        let many = Array(repeating: "4 Charmander MEW 4", count: 1_000)
        let output = NormalizeOCRLinesUseCase().execute(recognizedLines: many)
        #expect((output.candidateLines.count + output.unrecognizedLines.count) == (NormalizeOCRLinesUseCase.maxLines))
        let long = NormalizeOCRLinesUseCase().execute(recognizedLines: [
            String(repeating: "x", count: NormalizeOCRLinesUseCase.maxLineCharacters + 100)
        ])
        #expect((long.unrecognizedLines.first?.count ?? 0) <= (NormalizeOCRLinesUseCase.maxLineCharacters))
    }
}
