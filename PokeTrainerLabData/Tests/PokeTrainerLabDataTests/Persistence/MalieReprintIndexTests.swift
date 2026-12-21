import Foundation
import GRDB
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLabData

final class MalieReprintIndexTests: XCTestCase {
    func testBundledProviderEvidenceJoinsRealReprintsButNotSameNamePromos() {
        func lookup(_ id: String, _ name: String, language: CardLanguage = .english) -> String? {
            MalieReprintIndex.archetypeID(baseID: id, deckLimitID: "decklimit_pokemon_\(name)", language: language)
        }
        for language in [CardLanguage.english, .appDefault] {
            let munkidori = ["sv08.5-044", "sv06-095", "sv06.5-072", "me02.5-099"]
            XCTAssertEqual(Set(munkidori.map { lookup($0, "munkidori", language: language) }), ["0x4610268d"])
            let budew = ["sv08.5-004", "me02.5-016", "me02.5-221"]
            XCTAssertEqual(Set(budew.map { lookup($0, "budew", language: language) }), ["0xd19a434f"])
        }
        XCTAssertEqual(lookup("sv03.5-004", "charmander"), "0xc9249992")
        XCTAssertEqual(lookup("sv04.5-109", "charmander"), "0xc9249992")
        XCTAssertEqual(lookup("svp-044", "charmander"), "0xb0cdc48f")
        XCTAssertEqual(lookup("svp-047", "charmander"), "0x12404a8f")
        XCTAssertNil(lookup("sv08.5-004", "munkidori"))
        XCTAssertNil(lookup("sv08.5-004", "budew", language: .japanese))
    }

    func testNewTCGDexSyncAttachesFamilyToExistingVariantIDs() throws {
        let detail = try JSONDecoder().decode(TCGDexCardDetailDTO.self, from: Data("""
            {"id":"sv08.5-044","localId":"044","name":"Munkidori","category":"Pokemon",
             "variants":{"normal":true,"reverse":true},"set":{"id":"sv08.5","name":"Prismatic Evolutions"}}
            """.utf8))
        let rows = TCGDexMapper.mapCards(
            englishDetail: detail, localizedDetail: detail, language: .appDefault,
            fallbackSetCode: "sv08.5", fallbackSetAbbreviation: "PRE"
        )
        XCTAssertEqual(Set(rows.map(\.id)), ["sv08.5-044_it-IT", "sv08.5-044_it-IT__reverse"])
        XCTAssertTrue(rows.allSatisfy { $0.identity.archetypeID == "0x4610268d" })
        XCTAssertTrue(rows.allSatisfy { $0.identity.functionalCardID == "tcgdex_func_munkidori" })
    }

    func testMigratingV6MakesCatalogRistampeAvailableWithoutSync() async throws {
        let queue = try DatabaseQueue()
        try AppDatabase.migrator.migrate(queue, upTo: "v6")
        let italian = CardLanguage.appDefault
        func fixture(set: String, number: String) -> PokemonCard {
            let id = "\(set)-\(number)_it-IT"
            return PokemonCard(
                id: id, identity: CardIdentity(
                    variantID: id, functionalCardID: "previous-functional-id",
                    deckLimitID: "decklimit_pokemon_munkidori", localizedNameKey: "munkidori"
                ), name: "Munkidori", cardType: .pokemon, language: italian, setCode: set,
                collectorNumber: CollectorNumber(full: number, numerator: number, denominator: "", numeric: Int(number)),
                sourceMetadata: CardSourceMetadata(provider: .tcgDex), images: CardImages(front: nil)
            )
        }
        let first = fixture(set: "sv06", number: "095")
        let second = fixture(set: "sv08.5", number: "044")
        try await queue.write { db in
            try RecordMappers.record(from: first).insert(db)
            try RecordMappers.record(from: second).insert(db)
            try RecordMappers.record(from: CardOwnership(variantID: second.id, copiesCount: 2)).insert(db)
        }
        try AppDatabase.migrator.migrate(queue)
        let database = try AppDatabase(dbWriter: queue)
        let card = try await database.cardRepository.card(id: first.id, language: italian)
        let printings = try await FindCatalogPrintingsUseCase().execute(for: card, in: database.cardRepository)
        XCTAssertEqual(Set(printings.map(\.id)), [first.id, second.id])
        XCTAssertTrue(printings.allSatisfy { $0.identity.functionalCardID == "previous-functional-id" })
        let ownership = try await database.cardOwnershipRepository.ownership(for: second.id)
        XCTAssertEqual(ownership?.copiesCount, 2)
    }

    func testLegacyBackfillLeavesOtherIdentityAndPhysicalRowsAlone() throws {
        let db = try DatabaseQueue()
        try db.write { writer in
            try writer.execute(sql: """
                CREATE TABLE pokemon_card (id TEXT, language TEXT, deck_limit_id TEXT,
                    source_provider TEXT, archetype_id TEXT, physical_count INTEGER)
                """)
            for (id, name, provider) in [
                ("sv08.5-044_it-IT", "munkidori", CardSourceProvider.tcgDex.rawValue),
                ("sv08.5-044_it-IT__reverse", "munkidori", CardSourceProvider.tcgDex.rawValue),
                ("sv08.5-004_it-IT", "different-name", CardSourceProvider.tcgDex.rawValue),
                ("sv06-095_it-IT", "munkidori", CardSourceProvider.malie.rawValue)
            ] {
                try writer.execute(sql: "INSERT INTO pokemon_card VALUES (?, 'it-IT', ?, ?, NULL, 3)",
                    arguments: [id, "decklimit_pokemon_\(name)", provider])
            }
            try MalieReprintIndex.backfill(in: writer)
            try MalieReprintIndex.backfill(in: writer)
            let rows = try Row.fetchAll(writer, sql: "SELECT * FROM pokemon_card ORDER BY id")
            XCTAssertEqual(rows.map { $0["physical_count"] as Int }, [3, 3, 3, 3])
            XCTAssertEqual(rows.map { $0["archetype_id"] as String? }, [nil, nil, "0x4610268d", "0x4610268d"])
            XCTAssertEqual(rows.map { $0["id"] as String },
                ["sv06-095_it-IT", "sv08.5-004_it-IT", "sv08.5-044_it-IT", "sv08.5-044_it-IT__reverse"])
        }
    }
}
