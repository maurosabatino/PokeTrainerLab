import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class InternationalDeckCatalogTests {
    @Test
    func testAsianPrintingsCannotEnterAnyPhysicalDeckFormat() {
        let western = TestCardFactory.make(.init(id: "west", name: "Dreepy"))
        let japanese = TestCardFactory.make(.init(id: "jp", name: "Dreepy", language: .japanese))
        for format in [DeckFormat.standard, .expanded, .unlimited] {
            let legality = DeckPrintingLegality(format: format, catalog: [western, japanese])
            #expect((legality.resolve(japanese)) == .illegal)
            #expect(legality.isLegal(western))
        }
        let edit = EditDeckCardsUseCase().execute(deck: Deck(name: "Test"), edit: .add(card: japanese), catalog: [japanese])
        #expect(edit == .unsupportedCatalog(variantID: japanese.id))
    }

    @Test
    func testOnlyInternationalOwnedCopiesCountForDecks() {
        let row = CardOwnership(variantID: "mixed", copiesByLanguage: ["it-IT": 2, "en-US": 1, "ja-JP": 8])
        #expect((row.copiesCount) == 11)
        #expect((row.internationalDeckCopies(catalogLanguage: .appDefault)) == 3)
        #expect((row.internationalDeckCopies(catalogLanguage: .japanese)) == 0)
        let old = CardOwnership(variantID: "old", copiesCount: 4)
        #expect((old.internationalDeckCopies(catalogLanguage: .english)) == 4)
        #expect((old.internationalDeckCopies(catalogLanguage: .japanese)) == 0)
    }

    @Test
    func testJapaneseReprintCannotMakeWesternRotatedPrintingLegal() {
        let old = TestCardFactory.make(.init(id: "old", name: "Dreepy", regulationMark: "F", archetypeID: "a"))
        let japanese = TestCardFactory.make(.init(id: "jp", name: "Dreepy", regulationMark: "I", language: .japanese, archetypeID: "a"))
        #expect(!(DeckPrintingLegality(format: .standard, catalog: [old, japanese]).isLegal(old)))
    }

    @Test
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
                #expect((legality.resolve(card)) == (testCase.expected), Comment(rawValue: "Lingua: \(card.language), formato: \(format)"))
            }
        }
    }

    @Test
    func testCustomPolicyChangesPrintingLegality() {
        // Arrange: crea le due carte e la policy
        // Act: inizializza DeckPrintingLegality
        // Assert: verifica il risultato delle due carte
        let western = TestCardFactory.make(.init(id: "west", name: "Dreepy"))
        let japanese = TestCardFactory.make(.init(id: "jp", name: "Dreepy", language: .japanese))
        let languagePolicy = DeckLanguagePolicy(
            allowedLanguageCodes: ["ja"]
        )
        for format in [DeckFormat.standard, .expanded, .unlimited] {
            let legality = DeckPrintingLegality(
                format: format,
                catalog: [western, japanese],
                languagePolicy: languagePolicy
            )

            #expect(legality.isLegal(japanese))
            #expect(legality.resolve(western) == .illegal)
        }

    }
}
