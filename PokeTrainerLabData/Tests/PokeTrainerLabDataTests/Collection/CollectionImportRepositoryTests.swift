import GRDB
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLabData

final class CollectionImportRepositoryTests: XCTestCase {
    private let csv = """
    Type;Locale;Id;Number;Name;Variant;Quantity
    collection;International;sv01-1;1/198;Pineco;Normal;3
    collection;International;sv01-1;1/198;Pineco;Reverse Holo;2
    """

    func test_applyIsIdempotentPreservesHigherCountsAndOtherCards() async throws {
        let database = try AppDatabase.inMemory()
        let card = try fixtureCard()
        try await GRDBCardRepository(database: database).upsert([card])
        let importer = GRDBCollectionImportRepository(database: database)
        let parsed = try ParseCollectionCSVUseCase().execute(csv)
        let plan = try await importer.prepare(parsed, internationalLanguage: .english)
        XCTAssertEqual(plan.ownerships.count, 2)
        try await database.cardOwnershipRepository.save(CardOwnership(variantID: "other", copiesCount: 9))
        let before = try await database.cardOwnershipRepository.ownership(for: card.id)
        XCTAssertNil(before, "Preparing must not mutate ownership")
        try await importer.apply(plan)
        try await importer.apply(plan)
        let imported = try await database.cardOwnershipRepository.ownership(for: card.id)
        XCTAssertEqual(imported?.copiesCount, 3)
        try await database.cardOwnershipRepository.save(CardOwnership(variantID: card.id, copiesCount: 7))
        try await importer.apply(plan)
        let current = try await database.cardOwnershipRepository.ownership(for: card.id)
        let other = try await database.cardOwnershipRepository.ownership(for: "other")
        XCTAssertEqual(current?.copiesCount, 7)
        XCTAssertEqual(other?.copiesCount, 9)
        let cards = try await database.cardRepository.cards()
        XCTAssertEqual(cards.filter { $0.foil?.isReverse == true }.count, 1)
    }

    func test_applyRecordsDexPriceLedgerOnceForImportedDeltaOnly() async throws {
        let database = try AppDatabase.inMemory()
        let card = try fixtureCard()
        try await GRDBCardRepository(database: database).upsert([card])
        let deep = InMemoryDeepCollectionRepository()
        let importer = GRDBCollectionImportRepository(database: database, deepCollectionRepository: deep)
        let priced = [
            "Type;Category;Locale;Series;Set;Id;Number;Name;Variant;Rarity;Illustrator;Quantity;Price;Note 1",
            "collection;La Mia Collezione;International;Scarlet & Violet;Scarlet & Violet;sv1-1;1/198;Pineco;"
                + "Normal;Common;—;3;0,03\u{00A0}€;binder"
        ].joined(separator: "\n")
        let plan = try await importer.prepare(
            ParseCollectionCSVUseCase().execute(priced), internationalLanguage: .english
        )
        XCTAssertEqual(plan.ledgerEntries.count, 1)
        try await importer.apply(plan)
        try await importer.apply(plan)
        let ledger = try await deep.ledgerEntries()
        XCTAssertEqual(ledger.count, 1)
        XCTAssertEqual(ledger.first?.quantity, 3)
        XCTAssertEqual(ledger.first?.unitPrice, 0.03)
        XCTAssertEqual(ledger.first?.source, "Dex CSV")
    }

    func test_applyRollsBackAllCardsAndOwnershipOnWriteFailure() async throws {
        let database = try AppDatabase.inMemory()
        let plan = try ResolveCollectionImportUseCase().execute(
            ParseCollectionCSVUseCase().execute(csv), cards: [fixtureCard()], internationalLanguage: .english
        )
        try await database.dbWriter.write { db in
            try db.execute(sql: """
            CREATE TRIGGER fail_import BEFORE INSERT ON card_ownership
            WHEN NEW.variant_id LIKE '%dex%'
            BEGIN SELECT RAISE(ABORT, 'test failure'); END;
            """)
        }
        do {
            try await GRDBCollectionImportRepository(database: database).apply(plan)
            XCTFail("Expected transaction failure")
        } catch {
            let ownerships = try await database.cardOwnershipRepository.ownerships()
            let cards = try await database.cardRepository.cards()
            XCTAssertTrue(ownerships.isEmpty)
            XCTAssertTrue(cards.isEmpty)
        }
    }

    func test_loaderSupportsUTF16AndUTF8BOMWithoutLiveNetwork() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        for encoding in [String.Encoding.utf16LittleEndian, .utf16BigEndian, .utf8] {
            let bom: [UInt8] = encoding == .utf8 ? [0xEF, 0xBB, 0xBF] : encoding == .utf16LittleEndian ? [0xFF, 0xFE] : [0xFE, 0xFF]
            let url = directory.appendingPathComponent("collection.csv")
            let body = try XCTUnwrap(csv.data(using: encoding))
            try (Data(bom) + body).write(to: url)
            let parsed = try CollectionCSVFileLoader().load(url)
            XCTAssertEqual(parsed.rows.count, 2)
            XCTAssertEqual(parsed.rows.first?.quantity, 3)
        }
    }

    private func fixtureCard() throws -> PokemonCard {
        let dto = try JSONDecoder().decode(TCGDexCardDetailDTO.self, from: FixtureLoader.data("tcgdex_card_sv01-001_en"))
        return try XCTUnwrap(TCGDexMapper.mapCard(
            englishDetail: dto, localizedDetail: dto, language: .english,
            fallbackSetCode: "sv01", fallbackSetAbbreviation: "SVI"
        ))
    }
}
