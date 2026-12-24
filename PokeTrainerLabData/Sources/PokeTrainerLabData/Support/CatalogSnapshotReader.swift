import CryptoKit
import Foundation
import GRDB
import PokeTrainerLabDomain

/// Local, versioned public source snapshot. It deliberately does not own the
/// user database or activate itself at launch. Readers share existing domain
/// mappers, including the independent artwork overlay resolver.
public struct CatalogSnapshotReader: Sendable {
    public struct Manifest: Codable, Sendable {
        public struct SeriesFile: Codable, Sendable {
            public let path: String
            public let sha256: String
            public let size: Int
            public let count: Int
        }
        public struct Shard: Codable, Sendable {
            public let path: String
            public let language: String
            public let setCode: String
            public let sha256: String
            public let size: Int
            public let cardCount: Int
            public let distinctNumbers: Int
            public let expectedNumbers: Int?
            public let coverage: String
        }
        public let schemaVersion: Int
        public let kind: String
        public let source: String
        public let completeGlobalCatalog: Bool
        public let languages: [String]
        public let series: SeriesFile
        public let shards: [Shard]
        public let setCount: Int
        public let cardCount: Int
        public let coverage: [String: Int]
    }

    public struct ValidationReport: Sendable {
        public let incompatibleCardCount: Int
        public let compatibilityIssues: [String: Int]
    }

    public struct SetContents: Sendable {
        public let set: CardSet
        public let cards: [PokemonCard]
    }

    public let root: URL
    public let manifest: Manifest
    private static let manifestName = "snapshot-manifest-v1.json"
    private static let languages = ["it-IT", "ja-JP"]
    private static let seriesKeys = Set("id name number_of_set sort_order".split(separator: " ").map(String.init))
    private static let setKeys = Set("code language name abbreviation records_count total_count release_date legal_standard legal_expanded resource_path hash logo_url symbol_url series_id sort_order".split(separator: " ").map(String.init))
    private static let cardKeys = Set("id language set_code set_abbreviation name card_type regulation_mark collector_number_full collector_number_numerator collector_number_denominator collector_number_numeric rarity_designation rarity_icon foil_type foil_mask illustrator variant_id functional_card_id deck_limit_id localized_name_key archetype_id source_provider image_front image_foil image_etch pokemon_details_json trainer_details_json energy_details_json rule_marks_json rules_json".split(separator: " ").map(String.init))
    private static let jsonKeys = ["pokemon_details_json", "trainer_details_json", "energy_details_json", "rule_marks_json", "rules_json"]

    public static func bundledRevision() throws -> String {
        try CatalogArchive.bundled().index.revision
    }

    public static func bundled() throws -> Self {
        try Self(root: CatalogArchive.bundled().paperRoot())
    }

    public init(root: URL) throws {
        self.root = root
        let manifestData = try Data(contentsOf: root.appendingPathComponent(Self.manifestName))
        manifest = try JSONDecoder().decode(Manifest.self, from: manifestData)
        guard [1, 2].contains(manifest.schemaVersion), manifest.kind == "scopedSnapshot", !manifest.completeGlobalCatalog,
              manifest.languages == Self.languages, manifest.series.path == "series.json",
              !manifest.shards.isEmpty, manifest.cardCount >= 0, manifest.setCount >= 0 else {
            throw CatalogResourceIntegrityError("Unsupported snapshot scope")
        }
        var paths: Set<String> = [Self.manifestName, "series.json"]
        for shard in manifest.shards {
            guard Self.languages.contains(shard.language),
                  shard.setCode.range(of: "^[A-Za-z0-9._+\\-]+$", options: .regularExpression) != nil,
                  shard.setCode != ".", shard.setCode != "..",
                  shard.path == (manifest.schemaVersion == 1 ? "set-\(shard.language)--\(shard.setCode).json"
                    : try CatalogArchive.setPath(language: shard.language, code: shard.setCode)),
                  paths.insert(shard.path).inserted else { throw CatalogResourceIntegrityError("Invalid/duplicate snapshot shard") }
        }
        let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        var actual = Set<String>()
        while let url = enumerator?.nextObject() as? URL {
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard values.isSymbolicLink != true else { throw CatalogResourceIntegrityError("Unexpected snapshot symbolic link") }
            if values.isRegularFile == true {
                let base = root.resolvingSymlinksInPath().path + "/"
                let path = url.resolvingSymlinksInPath().path
                guard path.hasPrefix(base) else { throw CatalogResourceIntegrityError("File outside catalog root") }
                actual.insert(String(path.dropFirst(base.count)))
            }
        }
        guard actual == paths else { throw CatalogResourceIntegrityError("Missing/unlisted snapshot files") }
    }

    /// Check the full catalogue, one shard at a time; no database writes.
    public func validate() throws -> ValidationReport {
        try inspect(onSeries: { _ in }, onShard: { _, _ in })
    }

    /// One verified streaming pass; callbacks can stage raw records in a
    /// transaction. No second decode or unverified reread of the files.
    private func inspect(onSeries: ([SeriesRecord]) throws -> Void,
                         onShard: (CardSetRecord?, [PokemonCardRecord]) throws -> Void) throws -> ValidationReport {
        try Task.checkCancellation()
        let series = try seriesRecords()
        let seriesIDs = Set(series.map(\.id))
        guard seriesIDs.count == series.count else { throw CatalogResourceIntegrityError("Duplicate series IDs") }
        try onSeries(series)
        var cardIDs: Set<String> = []
        var sets = 0
        var incompatibles = 0
        var issues: [String: Int] = [:]
        var coverage: [String: Int] = [:]
        for shard in manifest.shards {
            try Task.checkCancellation()
            let records = try readRecords(shard)
            if let set = records.set {
                guard seriesIDs.contains(set.seriesID) else { throw CatalogResourceIntegrityError("Missing series for \(shard.path)") }
                sets += 1
            }
            for card in records.cards {
                let failures = Self.compatibilityIssues(card)
                if !failures.isEmpty { incompatibles += 1 }
                for failure in failures { issues[failure, default: 0] += 1 }
                guard cardIDs.insert("\(card.language)|\(card.id)").inserted else {
                    throw CatalogResourceIntegrityError("Duplicate card identity \(card.id)")
                }
            }
            coverage[shard.coverage, default: 0] += 1
            try onShard(records.set, records.cards)
        }
        guard cardIDs.count == manifest.cardCount, sets == manifest.setCount, coverage == manifest.coverage else {
            throw CatalogResourceIntegrityError("Snapshot manifest aggregate mismatch")
        }
        try Task.checkCancellation()
        return ValidationReport(incompatibleCardCount: incompatibles, compatibilityIssues: issues)
    }

    /// Atomic, cold-empty-only insertion. The writer transaction is the
    /// staging boundary: every checksum, aggregate and codec must pass before
    /// commit; any error/cancellation rolls back *all* catalog tables.
    public func seedIfEmpty(in database: AppDatabase) async throws -> CatalogSnapshotSeedResult {
        try Task.checkCancellation()
        return try await database.dbWriter.write { db in
            guard try CatalogSnapshotSeeder.catalogIsEmpty(db) else { return .skippedExisting }
            var insertedSeries = 0
            var insertedSets = 0
            var insertedCards = 0
            var quarantined = 0
            let report = try inspect(onSeries: { records in
                for record in records { try record.insert(db); insertedSeries += 1 }
            }, onShard: { metadata, cards in
                guard let metadata else { quarantined += cards.count; return }
                try metadata.insert(db)
                insertedSets += 1
                // Raw upstream records only: do not persist artwork overlays
                // or touch ownership, pricing, decks or user preferences.
                for record in cards {
                    try Task.checkCancellation()
                    try record.insert(db)
                    insertedCards += 1
                }
            })
            guard report.incompatibleCardCount == 0 else {
                throw CatalogResourceIntegrityError("Snapshot has \(report.incompatibleCardCount) unsupported gameplay records")
            }
            guard insertedSeries > 0, insertedSets > 0, insertedCards > 0 else {
                throw CatalogResourceIntegrityError("Snapshot does not contain a usable catalogue")
            }
            try Task.checkCancellation()
            return .seeded(series: insertedSeries, sets: insertedSets, cards: insertedCards, quarantinedCards: quarantined)
        }
    }

    /// Additive baseline reconciliation, never replacing a newer local
    /// provider row. Validates the complete archive before the checkpoint
    /// commits; failures roll back every added public row.
    func mergeMissing(in database: AppDatabase, revision: String) async throws -> CatalogSnapshotRefreshResult {
        try Task.checkCancellation()
        return try await database.dbWriter.write { db in
            if try String.fetchOne(db, sql: "SELECT revision FROM catalog_bundle_state WHERE id = 'paper'") == revision,
               try !CatalogSnapshotSeeder.catalogIsEmpty(db) {
                return .unchanged(revision: revision)
            }
            var seriesCount = 0, setsCount = 0, cardsCount = 0, quarantined = 0
            let report = try inspect(onSeries: { records in
                for record in records {
                    try record.insert(db, onConflict: .ignore)
                    seriesCount += db.changesCount
                }
            }, onShard: { metadata, cards in
                guard let metadata else { quarantined += cards.count; return }
                try metadata.insert(db, onConflict: .ignore)
                setsCount += db.changesCount
                for card in cards {
                    try Task.checkCancellation()
                    try card.insert(db, onConflict: .ignore)
                    cardsCount += db.changesCount
                }
            })
            guard report.incompatibleCardCount == 0 else {
                throw CatalogResourceIntegrityError("Snapshot has unsupported gameplay records")
            }
            // Ownership may have been restored before its public base
            // arrived. Retry those exact derived identities after merging.
            let owned = try String.fetchAll(db, sql: "SELECT variant_id FROM card_ownership WHERE copies_count > 0 AND instr(variant_id, '__dex_') > 0")
            for id in owned {
                try Task.checkCancellation()
                try GRDBCardOwnershipRepository.hydrateDerivedPrintingIfNeeded(variantID: id, in: db)
            }
            try Task.checkCancellation()
            try db.execute(sql: """
                INSERT INTO catalog_bundle_state (id, revision) VALUES ('paper', ?)
                ON CONFLICT(id) DO UPDATE SET revision = excluded.revision
                """, arguments: [revision])
            return .merged(revision: revision, series: seriesCount, sets: setsCount, cards: cardsCount,
                           quarantinedCards: quarantined)
        }
    }

    /// A set consumer receives actual Domain cards (artwork overlay resolution
    /// applied by the existing mapper). Orphan records remain diagnostic-only.
    public func readSet(code: String, language: CardLanguage) throws -> SetContents? {
        guard let shard = manifest.shards.first(where: { $0.language == language.identifier && $0.setCode == code }) else { return nil }
        let records = try readRecords(shard)
        guard let set = records.set else { return nil }
        guard records.cards.allSatisfy({ Self.compatibilityIssues($0).isEmpty }) else {
            throw CatalogResourceIntegrityError("Set contains unsupported gameplay schema: \(shard.path)")
        }
        return SetContents(set: RecordMappers.domain(from: set), cards: records.cards.map { RecordMappers.domain(from: $0) })
    }

    public func readSeries() throws -> [Series] { try seriesRecords().map { RecordMappers.domain(from: $0) } }

    private func verified(path: String, size: Int, sha256: String) throws -> [String: Any] {
        let url = root.appendingPathComponent(path)
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true, size > 0, values.fileSize == size else {
            throw CatalogResourceIntegrityError("Invalid snapshot file size: \(path)")
        }
        let data = try Data(contentsOf: url)
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard data.count == size, digest == sha256, let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["schemaVersion"] as? Int == 1 else { throw CatalogResourceIntegrityError("Snapshot hash/schema mismatch: \(path)") }
        return object
    }

    private func seriesRecords() throws -> [SeriesRecord] {
        let file = manifest.series
        let object = try verified(path: file.path, size: file.size, sha256: file.sha256)
        guard Set(object.keys) == ["schemaVersion", "records"], let rows = object["records"] as? [[String: Any]], rows.count == file.count else {
            throw CatalogResourceIntegrityError("Series count/schema mismatch")
        }
        return try rows.map { row in
            try Self.decode(SeriesRecord.self, row: row, keys: Self.seriesKeys)
        }
    }

    private func readRecords(_ shard: Manifest.Shard) throws -> (set: CardSetRecord?, cards: [PokemonCardRecord]) {
        let object = try verified(path: shard.path, size: shard.size, sha256: shard.sha256)
        guard Set(object.keys) == ["schemaVersion", "language", "setCode", "set", "cards"],
              object["language"] as? String == shard.language, object["setCode"] as? String == shard.setCode,
              let rows = object["cards"] as? [[String: Any]], rows.count == shard.cardCount else {
            throw CatalogResourceIntegrityError("Shard schema/count mismatch: \(shard.path)")
        }
        let set: CardSetRecord?
        if let source = object["set"] as? [String: Any] {
            set = try Self.decode(CardSetRecord.self, row: source, keys: Self.setKeys)
            guard set?.code == shard.setCode, set?.language == shard.language, set?.resourcePath.isEmpty == true else {
                throw CatalogResourceIntegrityError("Set identity mismatch: \(shard.path)")
            }
            try Self.publicURL(set?.logoURL); try Self.publicURL(set?.symbolURL)
        } else if object["set"] is NSNull { set = nil }
        else { throw CatalogResourceIntegrityError("Unexpected set metadata: \(shard.path)") }
        let cards = try rows.map { try Self.cardRecord($0, shard: shard) }
        let numbers = Set(cards.map(\.collectorNumberNumerator)).count
        let expected = set.map { max($0.recordsCount, $0.totalCount) }
        let status = expected.map { cards.isEmpty ? "empty" : numbers < $0 ? "belowExpected" : "atLeastExpected" } ?? "orphanSetMetadata"
        guard numbers == shard.distinctNumbers, expected == shard.expectedNumbers, status == shard.coverage,
              Set(cards.map(\.id)).count == cards.count else { throw CatalogResourceIntegrityError("Shard coverage mismatch: \(shard.path)") }
        return (set, cards)
    }

    private static func cardRecord(_ source: [String: Any], shard: Manifest.Shard) throws -> PokemonCardRecord {
        var row = source
        guard Set(row.keys) == cardKeys else { throw CatalogResourceIntegrityError("Unknown/missing card field") }
        for key in jsonKeys {
            guard let value = row[key] else { throw CatalogResourceIntegrityError("Missing nested card field") }
            if value is NSNull { continue }
            let data = try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .fragmentsAllowed])
            if ["rule_marks_json", "rules_json"].contains(key) {
                guard value is [Any] else { throw CatalogResourceIntegrityError("Expected rules array") }
            } else {
                guard value is [String: Any] else { throw CatalogResourceIntegrityError("Expected gameplay object") }
            }
            row[key] = String(decoding: data, as: UTF8.self)
        }
        let record = try decode(PokemonCardRecord.self, row: row, keys: cardKeys)
        guard record.language == shard.language, record.setCode == shard.setCode, record.id == record.variantID,
              !record.id.contains("__dex_"), record.sourceProvider == "tcgDex" else {
            throw CatalogResourceIntegrityError("Invalid public card identity in \(shard.path)")
        }
        try publicURL(record.imageFront); try publicURL(record.imageFoil); try publicURL(record.imageEtch)
        return record
    }

    /// Representation validity and runtime compatibility are distinct: legacy
    /// types may not exist in today's Domain enum. Keep source bytes and report
    /// incompatibility, never silently substitute unknown or discard details.
    private static func compatibilityIssues(_ record: PokemonCardRecord) -> [String] {
        var issues: [String] = []
        func check<T: Decodable>(_ type: T.Type, _ raw: String?, _ key: String) {
            guard let raw else { return }
            do { _ = try JSONDecoder().decode(type, from: Data(raw.utf8)) }
            catch { issues.append(key + ": " + String(describing: error)) }
        }
        check(PokemonDetails.self, record.pokemonDetailsJSON, "pokemon_details_json")
        check(TrainerDetails.self, record.trainerDetailsJSON, "trainer_details_json")
        check(EnergyDetails.self, record.energyDetailsJSON, "energy_details_json")
        check([CardRuleMark].self, record.ruleMarksJSON, "rule_marks_json")
        check([CardRuleBlock].self, record.rulesJSON, "rules_json")
        return issues
    }

    private static func publicURL(_ raw: String?) throws {
        guard let raw else { return }
        guard let value = URLComponents(string: raw), value.scheme == "https",
              ["assets.tcgdex.net", "www.pokemon-card.com"].contains(value.host ?? ""),
              value.user == nil, value.password == nil, value.port == nil,
              value.query == nil, value.fragment == nil else {
            throw CatalogResourceIntegrityError("Unapproved public URL")
        }
    }

    private static func decode<T: Decodable>(_ type: T.Type, row: [String: Any], keys: Set<String>) throws -> T {
        guard Set(row.keys) == keys else { throw CatalogResourceIntegrityError("Unexpected record schema") }
        return try JSONDecoder().decode(type, from: JSONSerialization.data(withJSONObject: row, options: [.sortedKeys]))
    }
}
