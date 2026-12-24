import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class ParseDeckImportUseCaseTests {
    private let useCase = ParseDeckImportUseCase()

    @Test
    func test_parses_ptcgl_format_english() {
        let input = """
        Pokémon: 1
        4 Dreepy TWM 128

        Trainer: 1
        4 Iono PAL 185

        Energy: 1
        4 Basic Lightning Energy SVE 4

        Total Cards: 12
        """
        let result = useCase.execute(text: input)
        #expect((result.lines.count) == 3)
        #expect((result.lines[0].section) == .pokemon)
        #expect((result.lines[1].section) == .trainer)
        #expect((result.lines[2].section) == .energy)
    }

    @Test
    func test_parses_italian_section_headers() {
        let input = """
        Pokemon: 1
        4 Dreepy TWM 128
        Carte Allenatore: 1
        4 Iono PAL 185
        Energia: 1
        4 Lampo SVE 4
        """
        let result = useCase.execute(text: input)
        #expect((result.lines.count) == 3)
        #expect((result.lines[1].section) == .trainer)
        #expect((result.lines[2].section) == .energy)
    }

    @Test
    func test_skipsFooterLine_inEnglishAndItalian() {
        let input = "Total Cards: 60\nTotale carte: 60\n"
        let result = useCase.execute(text: input)
        #expect((result.lines.count) == 0)
        #expect(result.ignoredLines.isEmpty)
        // The declared total disagrees with the (empty) list: warned.
        #expect((result.warnings) == [.totalCountMismatch(declared: 60, actual: 0)])
    }

    @Test
    func test_ignoresMalformedLines() {
        let input = """
        Pokemon:
        not a real line
        ZeroQuantity 0 SET 1
        4 Valid Card SET 100
        """
        let result = useCase.execute(text: input)
        #expect((result.lines.count) == 1)
        #expect((result.lines.first?.name) == "Valid Card")
        #expect((result.ignoredLines.count) == 2)
    }

    @Test
    func test_emptyInput_returnsEmptyResult() {
        let result = useCase.execute(text: "")
        #expect((result.lines.count) == 0)
        #expect((result.ignoredLines.count) == 0)
    }

    @Test
    func test_quantityMustBePositive() {
        let result = useCase.execute(text: "Pokemon:\n-3 NegCard SET 1\n0 ZeroCard SET 2")
        #expect((result.lines.count) == 0)
        #expect((result.ignoredLines.count) == 2)
    }

    @Test
    func test_setCodeIsUppercased() {
        let result = useCase.execute(text: "Pokemon:\n4 Test pal 1")
        #expect((result.lines.first?.setCode) == "PAL")
    }
}

extension ParseDeckImportUseCaseTests {
    @Test
    func test_quantityAboveSixty_isIgnored() {
        let result = ParseDeckImportUseCase().execute(
            text: "60 Basic Energy SVE 1\n61 Basic Energy SVE 1"
        )
        #expect((result.lines.map(\.quantity)) == [60])
        #expect((result.ignoredLines.count) == 1)
    }

    @Test
    func test_inputCaps_boundLinesTextAndFields() {
        let useCase = ParseDeckImportUseCase()
        let manyLines = Array(repeating: "4 Dreepy TWM 128", count: 10_000)
            .joined(separator: "\n")
        let capped = useCase.execute(text: manyLines)
        // 500 processed lines of 4 copies merge (chunked at 60):
        // 2000 copies, and the truncation is declared, not silent.
        #expect((capped.totalCards) == (ParseDeckImportUseCase.maxLines * 4))
        #expect((capped.lines.count) == 34)
        #expect(capped.warnings.contains(.inputTruncated))

        let longName = String(repeating: "A", count: ParseDeckImportUseCase.maxNameCharacters + 1)
        let fields = useCase.execute(text: """
        4 \(longName) TWM 128
        4 Dreepy TOOLONGSETCODE 128
        4 Dreepy TWM 1234567890123
        """)
        #expect(fields.lines.isEmpty)
        #expect((fields.ignoredLines.count) == 3)

        let overlong = useCase.execute(
            text: String(repeating: "x", count: ParseDeckImportUseCase.maxLineCharacters + 100)
        )
        #expect((overlong.ignoredLines.first?.count) == (ParseDeckImportUseCase.maxLineCharacters))
    }
}
