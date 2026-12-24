import Foundation
import GRDB
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLabData

@Suite(.serialized)
final class MalieReprintIndexTests {
    @Test
    func testBundledProviderEvidenceJoinsRealReprintsButNotSameNamePromos() {
        func lookup(_ id: String, _ name: String, language: CardLanguage = .english) -> String? {
            MalieReprintIndex.archetypeID(baseID: id, deckLimitID: "decklimit_pokemon_\(name)", language: language)
        }
        for language in [CardLanguage.english, .appDefault] {
            let munkidori = ["sv08.5-044", "sv06-095", "sv06.5-072", "me02.5-099"]
            #expect(Set(munkidori.map { lookup($0, "munkidori", language: language) }) == ["0x4610268d"])
            let budew = ["sv08.5-004", "me02.5-016", "me02.5-221"]
            #expect(Set(budew.map { lookup($0, "budew", language: language) }) == ["0xd19a434f"])
        }
        #expect(lookup("sv03.5-004", "charmander") == "0xc9249992")
        #expect(lookup("sv04.5-109", "charmander") == "0xc9249992")
        #expect(lookup("svp-044", "charmander") == "0xb0cdc48f")
        #expect(lookup("svp-047", "charmander") == "0x12404a8f")
        #expect(lookup("sv08.5-004", "munkidori") == nil)
        #expect(lookup("sv08.5-004", "budew", language: .japanese) == nil)
    }

    @Test
    func testHistoricalFamiliesAreBrowsableInWarmDatabaseWithoutChangingStoredIDs() async throws {
        let database = try AppDatabase.inMemory()
        let italian = CardLanguage.appDefault
        let reader = try CatalogSnapshotReader.bundled()
        let ultra = ["me01-131", "30th-128", "bw5-102", "bw9-122", "bw10-90", "xy2-99",
                     "xy6-93", "xy10-113", "sm1-135", "sm1-161", "sm3.5-68",
                     "swsh9-150", "swsh9-186", "swsh12.5-146"]
        let boss = ["me01-114", "swsh2-154", "swsh2-189", "swsh2-200",
                    "swsh4.5-58", "swsh9-132", "swsh11tg-TG24", "swshp-SWSH251"]
        let expected = ultra + boss
        var records: [PokemonCardRecord] = []
        for setCode in Set(expected.compactMap { $0.split(separator: "-").first.map(String.init) }) {
            let contents = try #require(try reader.readSet(code: setCode, language: italian))
            for card in contents.cards where expected.contains(card.id.replacingOccurrences(of: "_it-IT", with: "")) {
                if card.id == "me01-131_it-IT" || card.id == "me01-114_it-IT" {
                    records.append(RecordMappers.record(from: card))
                } else {
                    var legacy = RecordMappers.record(from: card)
                    legacy.archetypeID = nil
                    records.append(legacy)
                }
            }
        }
        #expect(records.count == expected.count)
        let seededRecords = records
        try await database.dbWriter.write { db in
            for record in seededRecords { try record.insert(db) }
            try RecordMappers.record(from: CardOwnership(variantID: "swsh2-154_it-IT", copiesCount: 3)).insert(db)
            // Same name and deck-limit key is not enough: this fabricated
            // printing is absent from the source crosswalk.
            var unrelated = try #require(seededRecords.first { $0.id == "swsh2-154_it-IT" })
            unrelated.id = "swsh2-999_it-IT"
            unrelated.variantID = unrelated.id
            unrelated.collectorNumberNumerator = "999"
            try unrelated.insert(db)
            var historicalConflict = try #require(seededRecords.first { $0.id == "swsh2-189_it-IT" })
            historicalConflict.id += "__reverse"
            historicalConflict.variantID = historicalConflict.id
            historicalConflict.archetypeID = "0x99999999"
            try historicalConflict.insert(db)
        }
        for (family, arc) in [(ultra, "0x506ed292"), (boss, "0xf8c39acd")] {
            let selected = try await database.cardRepository.card(id: family[0] + "_it-IT", language: italian)
            let direct = try await database.cardRepository.cards(matchingArchetypeIDs: [arc], language: italian)
            #expect(Set(direct.map(\.id)) == Set(family.map { $0 + "_it-IT" }))
            let result = try await FindCatalogPrintingsUseCase().execute(for: selected, in: database.cardRepository)
            #expect(Set(family.map { $0 + "_it-IT" }).isSubset(of: Set(result.map(\.id))))
            // Also start from the historical card: inverse navigation must
            // find the modern anchor and all verified historical siblings.
            for id in family.dropFirst().prefix(2) {
                let historical = try await database.cardRepository.card(id: id + "_it-IT", language: italian)
                #expect(historical.identity.archetypeID == arc)
                let reverse = try await FindCatalogPrintingsUseCase().execute(for: historical, in: database.cardRepository)
                #expect(Set(family.map { $0 + "_it-IT" }).isSubset(of: Set(reverse.map(\.id))))
            }
        }
        let stored = try await database.dbWriter.read { db in
            try PokemonCardRecord.filter(Column("id") == "swsh2-154_it-IT").fetchOne(db)
        }
        #expect(stored?.archetypeID == nil)
        #expect(stored?.deckLimitID == "decklimit_trainer_boss's-orders-(giovanni)")
        #expect((try await database.cardOwnershipRepository.ownership(for: "swsh2-154_it-IT"))?.copiesCount == 3)
        #expect(MalieReprintIndex.archetypeID(baseID: "swsh2-154", deckLimitID: "decklimit_trainer_boss's-orders-(giovanni)", language: .japanese) == nil)
    }

    @Test
    func testNewTCGDexSyncAttachesFamilyToExistingVariantIDs() throws {
        let detail = try JSONDecoder().decode(TCGDexCardDetailDTO.self, from: Data("""
        {"id":"sv08.5-044","localId":"044","name":"Munkidori","category":"Pokemon",
         "variants":{"normal":true,"reverse":true},"set":{"id":"sv08.5","name":"Prismatic Evolutions"}}
        """.utf8))
        let rows = TCGDexMapper.mapCards(
            englishDetail: detail, localizedDetail: detail, language: .appDefault,
            fallbackSetCode: "sv08.5", fallbackSetAbbreviation: "PRE"
        )
        #expect(Set(rows.map(\.id)) == ["sv08.5-044_it-IT", "sv08.5-044_it-IT__reverse"])
        #expect(rows.allSatisfy { $0.identity.archetypeID == "0x4610268d" })
        #expect(rows.allSatisfy { $0.identity.functionalCardID == "tcgdex_func_munkidori" })
    }

    @Test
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
        #expect(Set(printings.map(\.id)) == [first.id, second.id])
        #expect(printings.allSatisfy { $0.identity.functionalCardID == "previous-functional-id" })
        let ownership = try await database.cardOwnershipRepository.ownership(for: second.id)
        #expect((ownership?.copiesCount) == 2)
    }

    @Test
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
            #expect((rows.map { $0["physical_count"] as Int }) == [3, 3, 3, 3])
            #expect((rows.map { $0["archetype_id"] as String? }) == [nil, nil, "0x4610268d", "0x4610268d"])
            #expect((rows.map { $0["id"] as String }) == ["sv06-095_it-IT", "sv08.5-004_it-IT", "sv08.5-044_it-IT", "sv08.5-044_it-IT__reverse"])
        }
    }
}
