import XCTest
@testable import PokeTrainerLabDomain

final class ParseDeckImportUseCaseTests: XCTestCase {
    private let useCase = ParseDeckImportUseCase()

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
        XCTAssertEqual(result.lines.count, 3)
        XCTAssertEqual(result.lines[0].section, .pokemon)
        XCTAssertEqual(result.lines[1].section, .trainer)
        XCTAssertEqual(result.lines[2].section, .energy)
    }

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
        XCTAssertEqual(result.lines.count, 3)
        XCTAssertEqual(result.lines[1].section, .trainer)
        XCTAssertEqual(result.lines[2].section, .energy)
    }

    func test_skipsFooterLine_inEnglishAndItalian() {
        let input = "Total Cards: 60\nTotale carte: 60\n"
        let result = useCase.execute(text: input)
        XCTAssertEqual(result.lines.count, 0)
        XCTAssertTrue(result.ignoredLines.isEmpty)
        // The declared total disagrees with the (empty) list: warned.
        XCTAssertEqual(result.warnings, [.totalCountMismatch(declared: 60, actual: 0)])
    }

    func test_ignoresMalformedLines() {
        let input = """
        Pokemon:
        not a real line
        ZeroQuantity 0 SET 1
        4 Valid Card SET 100
        """
        let result = useCase.execute(text: input)
        XCTAssertEqual(result.lines.count, 1)
        XCTAssertEqual(result.lines.first?.name, "Valid Card")
        XCTAssertEqual(result.ignoredLines.count, 2)
    }

    func test_emptyInput_returnsEmptyResult() {
        let result = useCase.execute(text: "")
        XCTAssertEqual(result.lines.count, 0)
        XCTAssertEqual(result.ignoredLines.count, 0)
    }

    func test_quantityMustBePositive() {
        let result = useCase.execute(text: "Pokemon:\n-3 NegCard SET 1\n0 ZeroCard SET 2")
        XCTAssertEqual(result.lines.count, 0)
        XCTAssertEqual(result.ignoredLines.count, 2)
    }

    func test_setCodeIsUppercased() {
        let result = useCase.execute(text: "Pokemon:\n4 Test pal 1")
        XCTAssertEqual(result.lines.first?.setCode, "PAL")
    }
}

extension ParseDeckImportUseCaseTests {
    func test_quantityAboveSixty_isIgnored() {
        let result = ParseDeckImportUseCase().execute(
            text: "60 Basic Energy SVE 1\n61 Basic Energy SVE 1"
        )
        XCTAssertEqual(result.lines.map(\.quantity), [60])
        XCTAssertEqual(result.ignoredLines.count, 1)
    }

    func test_inputCaps_boundLinesTextAndFields() {
        let useCase = ParseDeckImportUseCase()
        let manyLines = Array(repeating: "4 Dreepy TWM 128", count: 10_000)
            .joined(separator: "\n")
        let capped = useCase.execute(text: manyLines)
        // 500 processed lines of 4 copies merge (chunked at 60):
        // 2000 copies, and the truncation is declared, not silent.
        XCTAssertEqual(capped.totalCards, ParseDeckImportUseCase.maxLines * 4)
        XCTAssertEqual(capped.lines.count, 34)
        XCTAssertTrue(capped.warnings.contains(.inputTruncated))

        let longName = String(repeating: "A", count: ParseDeckImportUseCase.maxNameCharacters + 1)
        let fields = useCase.execute(text: """
        4 \(longName) TWM 128
        4 Dreepy TOOLONGSETCODE 128
        4 Dreepy TWM 1234567890123
        """)
        XCTAssertTrue(fields.lines.isEmpty)
        XCTAssertEqual(fields.ignoredLines.count, 3)

        let overlong = useCase.execute(
            text: String(repeating: "x", count: ParseDeckImportUseCase.maxLineCharacters + 100)
        )
        XCTAssertEqual(overlong.ignoredLines.first?.count, ParseDeckImportUseCase.maxLineCharacters)
    }
}
