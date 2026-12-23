import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class CollectionImportTests {
    private let header = "Type;Locale;Id;Number;Name;Variant;Quantity"

    @Test
    func test_parseDexSkipsZeroAndOtherListsAndReportsInvalidCounts() throws {
        let parsed = try ParseCollectionCSVUseCase().execute("""
        \(header)
        collection;International;set1-1;1/100;Bulbasaur;Normal;3
        collection;International;set1-1;1/100;Bulbasaur;Reverse Holo;0
        wishlist;International;set1-2;2/100;Ivysaur;Normal;1
        collection;International;set1-3;3/100;Venusaur;Normal;-2
        """)
        #expect((parsed.rows.count) == 1)
        #expect((parsed.rows.first?.quantity) == 3)
        #expect((parsed.skippedRows) == 0)
        #expect((parsed.zeroQuantityRows) == 1)
        #expect((parsed.nonCollectionRows) == 1)
        #expect((parsed.totalRows) == 4)
        #expect((parsed.issues.first?.line) == 5)
        #expect((parsed.issues.first?.reason) == .invalidRow)
    }

    @Test
    func test_parseHandlesBOMQuotedSemicolonsEscapedQuotesAndNewlines() throws {
        let parsed = try ParseCollectionCSVUseCase().execute("""
        \u{FEFF}\(header)\r
        collection;International;set1-1;1/100;"Bulba; \"\"the great\"\"
        saur";Normal;1
        """)
        #expect((parsed.rows.first?.name) == "Bulba; \"the great\"\nsaur")
        #expect((parsed.rows.count) == 1)
    }

    @Test
    func test_parseRejectsUnclosedQuotesAndMissingOrDuplicateHeaders() {
        #expect(throws: (any Error).self) { _ = try ParseCollectionCSVUseCase().execute(header + "\ncollection;International;set1-1;1;\"open") }
        #expect(throws: (any Error).self) { _ = try ParseCollectionCSVUseCase().execute("Name;Quantity\nPineco;1") }
        #expect(throws: (any Error).self) { _ = try ParseCollectionCSVUseCase().execute(header + ";Name") }
    }

    @Test
    func test_resolveNormalizesZeroPaddingAndPreservesFinishesAndDuplicateCounts() throws {
        let parsed = try ParseCollectionCSVUseCase().execute("""
        \(header)
        collection;International;set1-001;001/100;Bulbasaur;Normal;2
        collection;International;set1-1;1/100;Bulbasaur;Normal;3
        collection;International;set1-1;1/100;Bulbasaur;Reverse Holo;1
        collection;International;set1-1;1/100;Bulbasaur;Quick Ball Holo;4
        """)
        let card = TestCardFactory.make()
        let plan = ResolveCollectionImportUseCase().execute(
            parsed, cards: [card], internationalLanguage: .english, allowSyntheticVariants: true
        )
        #expect(plan.issues.isEmpty)
        #expect((plan.ownerships.count) == 3)
        #expect((plan.copiesCount) == 10)
        #expect((plan.ownerships.first { $0.variantID == card.id }?.copiesCount) == 5)
        #expect((plan.cards.first { $0.foil?.isReverse == true }?.identity.deckLimitID) == (card.identity.deckLimitID))
        #expect(plan.cards.contains { $0.foil?.type == "Quick Ball Holo" })
        #expect((Set(plan.cards.map(\.id)).count) == 3)
        #expect((plan.cards.first { $0.foil != nil }?.images) == (card.images))
    }

    @Test
    func testExactDexCrosswalkMapsLegacySetAndProviderNumber() throws {
        let parsed = try ParseCollectionCSVUseCase().execute("""
        \(header)
        collection;International;base6-1;1/110;Charizard;Normal;1
        collection;International;bwp-bw004;BW004;Pikachu;Normal;2
        """)
        let first = TestCardFactory.make(.init(id: "lc-1", name: "Charizard", setCode: "lc"))
        let second = TestCardFactory.make(.init(id: "bwp-BW04", name: "Pikachu", setCode: "bwp",
                                                collectorNumberFull: "BW04", collectorNumberNumerator: "BW04"))
        let resolver = ResolveCollectionImportUseCase()
        #expect((resolver.setCode(for: parsed.rows[0])) == "lc")
        let plan = resolver.execute(parsed, cards: [first, second], internationalLanguage: .english)
        #expect(plan.issues.isEmpty)
        #expect((plan.copiesCount) == 3)
        #expect(Set(plan.cards.map(\.id)) == [first.id, second.id])
    }

    @Test
    func test_resolveReportsUnsupportedLocaleMissingCardAndInconsistentID() throws {
        let parsed = try ParseCollectionCSVUseCase().execute("""
        \(header)
        collection;Japanese;set1-1;1/100;Bulbasaur;Normal;1
        collection;International;set1-2;2/100;Ivysaur;Normal;1
        collection;International;set1-1;2/100;Bulbasaur;Normal;1
        """)
        let plan = ResolveCollectionImportUseCase().execute(parsed, cards: [TestCardFactory.make()], internationalLanguage: .english)
        #expect(plan.ownerships.isEmpty)
        #expect((plan.issues.map(\.reason)) == [.cardNotFound, .cardNotFound, .cardNotFound])
    }

    /// Reduced fixture with the real Dex export shape (UTF-16 is
    /// covered by the loader test): full header, Dex set codes,
    /// localized price, notes, a wishlist row and a Japanese row.
    @Test
    func test_realDexShapeMapsSetsVariantsPriceNotesAndDeclaresRest() throws {
        let fullHeader = "Type;Category;Locale;Series;Set;Id;Number;Name;Variant;"
            + "Rarity;Illustrator;Quantity;Price;Note 1;Note 2;Note 3;Note 4;Note 5"
        let rows = [
            "collection;La Mia Collezione;International;Scarlet & Violet;Obsidian Flames;sv3-198;198/197;"
                + "Gloom;Holo;Illustration Rare;Masako Tomii;2;11,57\u{00A0}€;binder A;;;;",
            "collection;La Mia Collezione;International;Mega Evolution;Mega Evolution;me1-1;1/132;Bulbasaur;"
                + "Reverse Holo;Common;HYOGONOSUKE;1;0,10\u{00A0}€;;;;;",
            "collection;La Mia Collezione;International;Mega Evolution;30th Celebration;me55-154;154/128;"
                + "Gengar ex;Holo;Special Illustration Rare;—;1;49,41\u{00A0}€;;;;;",
            "collection;La Mia Collezione;International;Scarlet & Violet;Black Bolt;sv105b-1;1/86;Genesect;"
                + "Poké Ball Holo;Common;—;1;—;;;;;",
            "standard;Da comprare;International;Scarlet & Violet;151;sv35-168;168/165;Charmander;Holo;"
                + "Illustration Rare;miki kudo;1;81,53\u{00A0}€;;;;;",
            "collection;La Mia Collezione;Japanese;Scarlet & Violet;Pokémon Card 151;jpn_sv2a-170;170/165;"
                + "Squirtle;Holo;Illustration Rare;Mitsuhiro Arita;1;23,18\u{00A0}€;;;;;",
            "collection;La Mia Collezione;International;Scarlet & Violet;Obsidian Flames;sv3-1;1/197;Oddish;"
                + "Normal;Common;—;0;0,03\u{00A0}€;;;;;"
        ]
        let parsed = try ParseCollectionCSVUseCase().execute(
            ([fullHeader] + rows).joined(separator: "\n")
        )
        #expect((parsed.totalRows) == 7)
        #expect((parsed.rows.count) == 5)
        #expect((parsed.nonCollectionRows) == 1)
        #expect((parsed.zeroQuantityRows) == 1)
        #expect((parsed.rows.first?.priceEUR) == 11.57)
        #expect((parsed.rows.first?.notes) == ["binder A"])
        let resolver = ResolveCollectionImportUseCase()
        #expect((resolver.setCode(for: parsed.rows[0])) == "sv03")
        #expect((resolver.setCode(for: parsed.rows[1])) == "me01")
        #expect((resolver.setCode(for: parsed.rows[2])) == "30th")
        #expect((resolver.setCode(for: parsed.rows[3])) == "sv10.5b")
        func card(_ id: String, _ set: String, _ number: String, _ foil: CardFoil?) -> PokemonCard {
            TestCardFactory.make(.init(
                id: id, setCode: set, collectorNumberFull: number,
                collectorNumberNumerator: String(number.split(separator: "/").first ?? ""),
                foil: foil
            ))
        }
        let cards = [
            card("sv03-198_en-US", "sv03", "198/197", CardFoil(type: "holo")),
            card("me01-001_en-US", "me01", "1/132", nil),
            card("me01-001_en-US__reverse", "me01", "1/132", CardFoil(type: "reverse", mask: "reverse")),
            card("30th-154_en-US", "30th", "154/128", CardFoil(type: "holo")),
            card("sv10.5b-001_en-US", "sv10.5b", "1/86", nil),
            card(
                "sv10.5b-001_en-US__reverse+foil-poke-ball", "sv10.5b", "1/86",
                CardFoil(type: "reverse+foil-poke-ball", mask: "reverse")
            ),
            TestCardFactory.make(.init(
                id: "sv2a-170_ja-JP", setCode: "sv2a",
                collectorNumberFull: "170/165", collectorNumberNumerator: "170",
                foil: CardFoil(type: "holo"), language: .japanese
            ))
        ]
        let plan = resolver.execute(parsed, cards: cards, internationalLanguage: .english)
        #expect((plan.ownerships.count) == 5)
        #expect((plan.copiesCount) == 6)
        #expect(plan.issues.isEmpty)
        #expect(plan.syntheticVariantIDs.isEmpty)
        #expect((plan.ledgerEntries.count) == 5)
        #expect(isApproximatelyEqual(plan.ledgerValueEUR, 11.57 * 2 + 0.10 + 49.41 + 23.18, accuracy: 0.001))
        let again = resolver.execute(parsed, cards: cards, internationalLanguage: .english)
        #expect((plan.ledgerEntries.map(\.id)) == (again.ledgerEntries.map(\.id)))
    }

    @Test
    func test_importHoloForMoltresUsesStamped011AndKeeps130Separate() throws {
        let parsed = try ParseCollectionCSVUseCase().execute("""
        \(header)
        collection;International;me55-11;011/128;Moltres;Holo;2
        collection;International;me55-130;130/128;Moltres;Holo;1
        """)
        let italian = CardLanguage.appDefault
        let regular = TestCardFactory.make(.init(
            id: "30th-011_it-IT", setCode: "30th", collectorNumberFull: "011/128",
            collectorNumberNumerator: "011", foil: CardFoil(type: "normal+stamp-30th-anniversary"), language: italian
        ))
        let illustration = TestCardFactory.make(.init(
            id: "30th-130_it-IT", setCode: "30th", collectorNumberFull: "130/128",
            collectorNumberNumerator: "130", foil: CardFoil(type: "holo+stamp-30th-anniversary"), language: italian
        ))
        let plan = ResolveCollectionImportUseCase().execute(
            parsed, cards: [regular, illustration], internationalLanguage: italian, allowSyntheticVariants: true
        )
        #expect(plan.issues.isEmpty)
        #expect(plan.syntheticVariantIDs.isEmpty)
        #expect(Dictionary(uniqueKeysWithValues: plan.ownerships.map { ($0.variantID, $0.copiesCount) }) == [regular.id: 2, illustration.id: 1])
        #expect(Set(plan.ledgerEntries.map(\.variantID)) == [regular.id, illustration.id])
    }

    @Test
    func test_internationalUsesSelectedLanguageWithoutChangingExplicitLocales() {
        let resolver = ResolveCollectionImportUseCase()
        #expect((resolver.language(for: "International", internationalLanguage: .appDefault)) == .appDefault)
        #expect((resolver.language(for: "English", internationalLanguage: .appDefault)) == .english)
        #expect((resolver.language(for: "unknown", internationalLanguage: .appDefault)) == nil)
    }
}
