import XCTest
@testable import PokeTrainerLabDomain

final class CollectionImportTests: XCTestCase {
    private let header = "Type;Locale;Id;Number;Name;Variant;Quantity"

    func test_parseDexSkipsZeroAndOtherListsAndReportsInvalidCounts() throws {
        let parsed = try ParseCollectionCSVUseCase().execute("""
        \(header)
        collection;International;set1-1;1/100;Bulbasaur;Normal;3
        collection;International;set1-1;1/100;Bulbasaur;Reverse Holo;0
        wishlist;International;set1-2;2/100;Ivysaur;Normal;1
        collection;International;set1-3;3/100;Venusaur;Normal;-2
        """)
        XCTAssertEqual(parsed.rows.count, 1)
        XCTAssertEqual(parsed.rows.first?.quantity, 3)
        XCTAssertEqual(parsed.skippedRows, 2)
        XCTAssertEqual(parsed.issues.first?.line, 5)
        XCTAssertEqual(parsed.issues.first?.reason, .invalidRow)
    }

    func test_parseHandlesBOMQuotedSemicolonsEscapedQuotesAndNewlines() throws {
        let parsed = try ParseCollectionCSVUseCase().execute("""
        \u{FEFF}\(header)\r
        collection;International;set1-1;1/100;"Bulba; \"\"the great\"\"
        saur";Normal;1
        """)
        XCTAssertEqual(parsed.rows.first?.name, "Bulba; \"the great\"\nsaur")
        XCTAssertEqual(parsed.rows.count, 1)
    }

    func test_parseRejectsUnclosedQuotesAndMissingOrDuplicateHeaders() {
        XCTAssertThrowsError(try ParseCollectionCSVUseCase().execute(header + "\ncollection;International;set1-1;1;\"open"))
        XCTAssertThrowsError(try ParseCollectionCSVUseCase().execute("Name;Quantity\nPineco;1"))
        XCTAssertThrowsError(try ParseCollectionCSVUseCase().execute(header + ";Name"))
    }

    func test_resolveNormalizesZeroPaddingAndPreservesFinishesAndDuplicateCounts() throws {
        let parsed = try ParseCollectionCSVUseCase().execute("""
        \(header)
        collection;International;set1-001;001/100;Bulbasaur;Normal;2
        collection;International;set1-1;1/100;Bulbasaur;Normal;3
        collection;International;set1-1;1/100;Bulbasaur;Reverse Holo;1
        collection;International;set1-1;1/100;Bulbasaur;Quick Ball Holo;4
        """)
        let card = TestCardFactory.make()
        let plan = ResolveCollectionImportUseCase().execute(parsed, cards: [card], internationalLanguage: .english)
        XCTAssertTrue(plan.issues.isEmpty)
        XCTAssertEqual(plan.ownerships.count, 3)
        XCTAssertEqual(plan.copiesCount, 10)
        XCTAssertEqual(plan.ownerships.first { $0.variantID == card.id }?.copiesCount, 5)
        XCTAssertEqual(plan.cards.first { $0.foil?.isReverse == true }?.identity.deckLimitID, card.identity.deckLimitID)
        XCTAssertTrue(plan.cards.contains { $0.foil?.type == "Quick Ball Holo" })
        XCTAssertEqual(Set(plan.cards.map(\.id)).count, 3)
        XCTAssertEqual(plan.cards.first { $0.foil != nil }?.images, card.images)
    }

    func test_resolveReportsUnsupportedLocaleMissingCardAndInconsistentID() throws {
        let parsed = try ParseCollectionCSVUseCase().execute("""
        \(header)
        collection;Japanese;set1-1;1/100;Bulbasaur;Normal;1
        collection;International;set1-2;2/100;Ivysaur;Normal;1
        collection;International;set1-1;2/100;Bulbasaur;Normal;1
        """)
        let plan = ResolveCollectionImportUseCase().execute(parsed, cards: [TestCardFactory.make()], internationalLanguage: .english)
        XCTAssertTrue(plan.ownerships.isEmpty)
        XCTAssertEqual(plan.issues.map(\.reason), [.unsupportedLanguage, .cardNotFound, .cardNotFound])
    }

    func test_internationalUsesSelectedLanguageWithoutChangingExplicitLocales() {
        let resolver = ResolveCollectionImportUseCase()
        XCTAssertEqual(resolver.language(for: "International", internationalLanguage: .appDefault), .appDefault)
        XCTAssertEqual(resolver.language(for: "English", internationalLanguage: .appDefault), .english)
        XCTAssertNil(resolver.language(for: "unknown", internationalLanguage: .appDefault))
    }
}
