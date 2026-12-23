import XCTest
@testable import PokeTrainerLabDomain

final class InternationalDeckCatalogTests: XCTestCase {
    func testAsianPrintingsCannotEnterAnyPhysicalDeckFormat() {
        let western = TestCardFactory.make(.init(id: "west", name: "Dreepy"))
        let japanese = TestCardFactory.make(.init(id: "jp", name: "Dreepy", language: .japanese))
        for format in [DeckFormat.standard, .expanded, .unlimited] {
            let legality = DeckPrintingLegality(format: format, catalog: [western, japanese])
            XCTAssertEqual(legality.resolve(japanese), .illegal)
            XCTAssertTrue(legality.isLegal(western))
        }
        let edit = EditDeckCardsUseCase().execute(deck: Deck(name: "Test"), edit: .add(card: japanese), catalog: [japanese])
        XCTAssertEqual(edit, .unsupportedCatalog(variantID: japanese.id))
    }

    func testOnlyInternationalOwnedCopiesCountForDecks() {
        let row = CardOwnership(variantID: "mixed", copiesByLanguage: ["it-IT": 2, "en-US": 1, "ja-JP": 8])
        XCTAssertEqual(row.copiesCount, 11)
        XCTAssertEqual(row.internationalDeckCopies(catalogLanguage: .appDefault), 3)
        XCTAssertEqual(row.internationalDeckCopies(catalogLanguage: .japanese), 0)
        let old = CardOwnership(variantID: "old", copiesCount: 4)
        XCTAssertEqual(old.internationalDeckCopies(catalogLanguage: .english), 4)
        XCTAssertEqual(old.internationalDeckCopies(catalogLanguage: .japanese), 0)
    }

    func testJapaneseReprintCannotMakeWesternRotatedPrintingLegal() {
        let old = TestCardFactory.make(.init(id: "old", name: "Dreepy", regulationMark: "F", archetypeID: "a"))
        let japanese = TestCardFactory.make(.init(id: "jp", name: "Dreepy", regulationMark: "I", language: .japanese, archetypeID: "a"))
        XCTAssertFalse(DeckPrintingLegality(format: .standard, catalog: [old, japanese]).isLegal(old))
    }

    func testEuropeanLanguagePolicyAcrossFormats() {
        let cases: [(language: CardLanguage, expected: CardFormatLegality)] = [
            (.italian, .legal),
            (.english, .legal),
            (.french, .legal),
            (.german, .legal),
            (.spanish, .legal),
            (.portuguese, .legal),
            (.japanese, .illegal),
            (.korean, .illegal),
            (.chinese, .illegal),
            (.unknown, .illegal)
        ]

        let cards = cases.map { testCase in
            let language = testCase.language

            return TestCardFactory.make(.init(
                id: language.identifier,
                name: "Dreepy",
                language: language
            ))
        }

        for format in [DeckFormat.standard, .expanded, .unlimited] {
            let legality = DeckPrintingLegality(
                format: format,
                catalog: cards
            )

            for (card, testCase) in zip(cards, cases) {
                XCTAssertEqual(
                    legality.resolve(card),
                    testCase.expected,
                    "Lingua: \(card.language), formato: \(format)"
                )
            }
        }
    }
}
