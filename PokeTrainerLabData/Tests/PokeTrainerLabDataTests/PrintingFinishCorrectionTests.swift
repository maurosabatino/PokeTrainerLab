import Foundation
import GRDB
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLabData

@Suite(.serialized)
struct PrintingFinishCorrectionTests {
    private let legacy = "SV8a-001_ja-JP__reverse"

    @Test
    func everyCorrectionPreservesPaperIdentityAndRowCount() throws {
        let archive = try CatalogArchive.bundled()
        let reader = try CatalogSnapshotReader.bundled()
        var total = 0
        for entry in archive.index.printingCorrections ?? [] {
            let shard = try PrintingFinishCorrectionShard.decode(from: archive, entry: entry)
            let contents = try #require(try reader.readSet(code: entry.code, language: .japanese))
            let paperEntry = try #require(archive.index.paper.sets.first { $0.code == entry.code && $0.language == entry.language })
            let raw = try #require(try JSONSerialization.jsonObject(with: archive.data(paperEntry.file)) as? [String: Any])
            let rows = try #require(raw["cards"] as? [[String: Any]])
            #expect(contents.cards.count == rows.count)
            #expect(Set(contents.cards.map(\.id)) == Set(rows.compactMap { $0["id"] as? String }))
            for (id, correction) in shard.entries {
                let original = try #require(rows.first { ($0["id"] as? String) == id })
                #expect(original["foil_type"] as? String == "reverse")
                let corrected = try #require(contents.cards.first { $0.id == id })
                #expect(corrected.identity.variantID == id)
                #expect(corrected.foil?.type == correction.toType)
                #expect(corrected.foil?.mask == "reverse")
                total += 1
            }
        }
        #expect(total == 167)
    }

    @Test
    func warmDatabaseReadDoesNotChangeOwnedVariantOrStoredRecord() async throws {
        let reader = try CatalogSnapshotReader.bundled()
        let set = try #require(try reader.readSet(code: "SV8a", language: .japanese))
        let corrected = try #require(set.cards.first { $0.id == legacy })
        var raw = RecordMappers.record(from: corrected)
        raw.foilType = "reverse"
        let snapshot = raw
        let database = try AppDatabase.inMemory()
        try await database.dbWriter.write { db in
            try snapshot.insert(db)
            try CardOwnershipRecord(variantID: snapshot.variantID, copiesCount: 3, updatedAt: Date(timeIntervalSince1970: 123)).insert(db)
        }
        let read = try #require(try await database.cardRepository.card(id: legacy, language: .japanese))
        #expect(read.id == legacy)
        #expect(read.foil?.ballPattern == .pokeBall)
        let persisted = try await database.dbWriter.read { db in
            (try PokemonCardRecord.fetchOne(db, sql: "SELECT * FROM pokemon_card WHERE id = ?", arguments: [snapshot.id]),
             try CardOwnershipRecord.fetchOne(db, key: snapshot.variantID))
        }
        #expect(persisted.0?.foilType == "reverse")
        #expect(persisted.1?.copiesCount == 3)
        #expect(persisted.1?.updatedAt == Date(timeIntervalSince1970: 123))
    }

    @Test(arguments: ["reverse", "explicit", "both"])
    func providerVariantChangesKeepLegacyIdentityAndMarketplaceProduct(mode: String) throws {
        let normal = ["type": "normal", "size": "standard", "thirdParty": ["tcgplayer": 602319]] as [String: Any]
        let reverse = ["type": "reverse", "size": "standard", "thirdParty": ["tcgplayer": 602320, "cardmarket": 123456]] as [String: Any]
        let explicit = ["type": "reverse", "size": "standard", "foil": "poke-ball", "thirdParty": ["tcgplayer": 602320, "cardmarket": 123456]] as [String: Any]
        let master = ["type": "reverse", "size": "standard", "foil": "masterball", "thirdParty": ["tcgplayer": 604502]] as [String: Any]
        let variants = [normal, master] + (mode == "both" ? [reverse, explicit] : mode == "reverse" ? [reverse] : [explicit])
        let json: [String: Any] = ["id": "SV8a-001", "name": "スボミー", "localId": "001", "category": "Pokemon", "set": ["id": "SV8a"], "variants_detailed": variants]
        let dto = try JSONDecoder().decode(TCGDexCardDetailDTO.self, from: JSONSerialization.data(withJSONObject: json))
        let rows = TCGDexMapper.mapCards(englishDetail: dto, localizedDetail: dto, language: .japanese, fallbackSetCode: "SV8a", fallbackSetAbbreviation: "SV8a")
        #expect(rows.count == 3)
        let printing = try #require(rows.first { $0.id == legacy })
        #expect(printing.foil?.ballPattern == .pokeBall)
        #expect(rows.filter { $0.foil?.ballPattern == .pokeBall }.count == 1)
        #expect(TCGDexMapper.cardmarketProductIDsByPrinting(dto, baseVariantID: "SV8a-001_ja-JP")?[legacy] == 123456)
        let unrelated = TCGDexMapper.mapCards(englishDetail: dto, localizedDetail: dto, language: .appDefault, fallbackSetCode: "SV8a", fallbackSetAbbreviation: "SV8a")
        #expect(unrelated.allSatisfy { $0.id != legacy })
    }
}
