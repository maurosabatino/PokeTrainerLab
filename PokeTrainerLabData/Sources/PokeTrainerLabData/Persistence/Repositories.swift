import Foundation
import GRDB
import PokeTrainerLabDomain

// GRDB implementations of the Domain repository protocols. Domain types only —
// records and Database APIs never leak out.

public struct GRDBSeriesRepository: Sendable {
    let database: AppDatabase

    public func upsert(_ series: [Series]) async throws {
        try await database.dbWriter.write { db in
            for entry in series {
                try RecordMappers.record(from: entry).upsert(db)
            }
        }
    }

    public func all() async throws -> [Series] {
        // DESC so newest series appears at the top — TCGDex returns series
        // oldest-first in `/series`, but UI expects most-recent-first.
        try await database.dbWriter.read { db in
            try SeriesRecord.order(Column("sort_order").desc).fetchAll(db).map(RecordMappers.domain(from:))
        }
    }

    public func series(id: String) async throws -> Series? {
        try await database.dbWriter.read { db in
            try SeriesRecord.fetchOne(db, key: id).map(RecordMappers.domain(from:))
        }
    }
}

struct GRDBCardSetRepository: CardSetRepository {
    let database: AppDatabase

    func sets(language: CardLanguage) async throws -> [CardSet] {
        // Newest-first: TCGDex sets list is oldest→newest so we just flip
        // the order at read-time rather than rewriting sort_order on every sync.
        try await database.dbWriter.read { db in
            try CardSetRecord
                .filter(Column("language") == language.identifier)
                .order(Column("sort_order").desc)
                .fetchAll(db)
                .map(RecordMappers.domain(from:))
        }
    }

    func setsBySeries(language: CardLanguage) async throws -> [(Series, [CardSet])] {
        try await database.dbWriter.read { db in
            let seriesRecords = try SeriesRecord.order(Column("sort_order").desc).fetchAll(db)
            let setRecords = try CardSetRecord
                .filter(Column("language") == language.identifier)
                .order(Column("sort_order").asc)
                .fetchAll(db)
            let setsBySeriesID = Dictionary(grouping: setRecords, by: \.seriesID)
            return seriesRecords.compactMap { seriesRecord -> (Series, [CardSet])? in
                let matchingSets = (setsBySeriesID[seriesRecord.id] ?? []).map(RecordMappers.domain(from:))
                return matchingSets.isEmpty ? nil : (RecordMappers.domain(from: seriesRecord), matchingSets)
            }
        }
    }

    // Convenience for callers that want to upsert sets directly (used by SyncOrchestrator).
    func upsert(_ sets: [CardSet]) async throws {
        try await database.dbWriter.write { db in
            for entry in sets {
                try RecordMappers.record(from: entry).upsert(db)
            }
        }
    }
}

struct GRDBCardRepository: CardRepository {
    let database: AppDatabase
    private let cardResolver = LocalizedCardResolver()

    func searchCatalog() async throws -> CardSearchCatalog {
        try await database.cardSearchCache.snapshot {
            let cards = try await cards()
            let index = try await BuildCardSearchIndexUseCase().buildCancellable(cards: cards)
            return CardSearchCatalog(cards: cards, index: index)
        }
    }

    func cards() async throws -> [PokemonCard] {
        try await database.dbWriter.read { db in
            try cardResolver.resolve(PokemonCardRecord.filter(AnniversaryCatalogAliases.visible).fetchAll(db), in: db)
        }
    }

    func cards(language: CardLanguage) async throws -> [PokemonCard] {
        try await database.dbWriter.read { db in
            let records = try PokemonCardRecord.filter(Column("language") == language.identifier)
                .filter(AnniversaryCatalogAliases.visible).fetchAll(db)
            return try cardResolver.resolve(records, in: db)
        }
    }

    func cards(variantIDs: Set<String>, deckLimitIDs: Set<String>, functionalCardIDs: Set<String>) async throws -> [PokemonCard] {
        guard !variantIDs.isEmpty || !deckLimitIDs.isEmpty || !functionalCardIDs.isEmpty else { return [] }
        return try await database.dbWriter.read { db in
            var records: [PokemonCardRecord] = []
            var seen: [String: Set<String>] = [:]
            for (column, values) in [("id", variantIDs), ("deck_limit_id", deckLimitIDs), ("functional_card_id", functionalCardIDs)] {
                let keys = Array(values)
                for offset in stride(from: 0, to: keys.count, by: 500) {
                    let chunk = Array(keys[offset ..< min(offset + 500, keys.count)])
                    let request = PokemonCardRecord.filter(chunk.contains(Column(column)))
                    let matches = try (column == "id" ? request : request.filter(AnniversaryCatalogAliases.visible)).fetchAll(db)
                    for record in matches where seen[record.id, default: []].insert(record.language).inserted {
                        records.append(record)
                    }
                }
            }
            return try cardResolver.resolve(records, in: db)
        }
    }

    func cards(set: CardSet) async throws -> [PokemonCard] {
        try await cards(setCode: set.code, language: set.language)
    }

    /// Set-code variant for callers that never loaded the `CardSet` row
    /// (SyncOrchestrator used to fetch every set of the language just to
    /// find one, then load its cards).
    func cards(setCode: String, language: CardLanguage) async throws -> [PokemonCard] {
        try await database.dbWriter.read { db in
            let records = try PokemonCardRecord
                .filter(Column("set_code") == setCode && Column("language") == language.identifier)
                .filter(AnniversaryCatalogAliases.visible)
                .fetchAll(db)
            return try cardResolver.resolve(records, in: db)
        }
    }

    func card(id: PokemonCard.ID, language: CardLanguage) async throws -> PokemonCard {
        try await database.dbWriter.read { db in
            try resolveCard(id: id, language: language, in: db)
        }
    }

    func cardForBrowsing(id: PokemonCard.ID, language: CardLanguage) async throws -> PokemonCard {
        try await database.dbWriter.read { db in
            let canonicalID = try AnniversaryCatalogAliases.canonicalID(for: id, language: language, in: db)
            return try resolveCard(id: canonicalID ?? id, language: language, in: db)
        }
    }

    private func resolveCard(id: PokemonCard.ID, language: CardLanguage, in db: Database) throws -> PokemonCard {
        // IDs can repeat in other languages; use the composite catalog key.
        guard let record = try PokemonCardRecord
            .filter(Column("id") == id && Column("language") == language.identifier)
            .fetchOne(db)
        else {
            throw CardRepositoryError.cardNotFound(id: id)
        }
        return try cardResolver.resolve(record, in: db)
    }

    func cards(matchingDeckLimitID deckLimitID: String, language: CardLanguage) async throws -> [PokemonCard] {
        try await database.dbWriter.read { db in
            let records = try PokemonCardRecord
                .filter(Column("deck_limit_id") == deckLimitID && Column("language") == language.identifier)
                .filter(AnniversaryCatalogAliases.visible)
                .fetchAll(db)
            return try cardResolver.resolve(records, in: db)
        }
    }

    func cards(matchingArchetypeIDs ids: Set<String>, language: CardLanguage?) async throws -> [PokemonCard] {
        guard !ids.isEmpty else { return [] }
        let sorted = ids.sorted()
        return try await database.dbWriter.read { db in
            var records: [PokemonCardRecord] = []
            for start in stride(from: 0, to: sorted.count, by: 400) {
                let chunk = Array(sorted[start..<min(start + 400, sorted.count)])
                var query = PokemonCardRecord.filter(chunk.contains(Column("archetype_id")))
                    .filter(AnniversaryCatalogAliases.visible)
                if let language { query = query.filter(Column("language") == language.identifier) }
                records += try query.fetchAll(db)
            }
            // The old database can have a null archetype for a verified
            // printing. The reverse index is bounded by the
            // requested family IDs; query the existing deck-limit index and
            // then filter by exact printing identity in RecordMappers.
            let limits = MalieReprintIndex.deckLimits(for: ids).sorted()
            for start in stride(from: 0, to: limits.count, by: 400) {
                let chunk = Array(limits[start..<min(start + 400, limits.count)])
                var query = PokemonCardRecord
                    .filter(chunk.contains(Column("deck_limit_id")))
                    .filter(Column("archetype_id") == nil)
                    .filter(AnniversaryCatalogAliases.visible)
                if let language { query = query.filter(Column("language") == language.identifier) }
                records += try query.fetchAll(db)
            }
            return try cardResolver.resolve(records, in: db).filter {
                $0.identity.archetypeID.map(ids.contains) == true
            }
        }
    }

    func cards(matchingName name: String, language: CardLanguage) async throws -> [PokemonCard] {
        let safeName = name
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "%", with: "\\%")
            .replacingOccurrences(of: "_", with: "\\_")
        return try await database.dbWriter.read { db in
            let records = try PokemonCardRecord
                .filter(sql: "name LIKE ? ESCAPE '\\' AND language = ?",
                        arguments: ["%\(safeName)%", language.identifier])
                .filter(AnniversaryCatalogAliases.visible)
                .fetchAll(db)
            return try cardResolver.resolve(records, in: db)
        }
    }

    func cards(
        setAbbreviation: String,
        collectorNumber: String,
        language: CardLanguage
    ) async throws -> [PokemonCard] {
        try await database.dbWriter.read { db in
            // 1. Validate the abbreviation exists for this language.
            guard let setCode = try String.fetchOne(
                db,
                sql: "SELECT code FROM card_set WHERE abbreviation = ? AND language = ? LIMIT 1",
                arguments: [setAbbreviation, language.identifier]
            ) else {
                throw CardRepositoryError.setNotInCatalog(abbreviation: setAbbreviation)
            }
            // 2. Return every card whose collector-number numerator matches.
            let records = try PokemonCardRecord
                .filter(Column("set_code") == setCode
                        && Column("language") == language.identifier
                        && Column("collector_number_numerator") == collectorNumber)
                .filter(AnniversaryCatalogAliases.visible)
                .fetchAll(db)
            return try cardResolver.resolve(records, in: db)
        }
    }

    // MARK: - Lightweight projection

    /// Explicit column list, no `*_json` blob is ever selected. No
    /// `ORDER BY`: summaries keep the same table-scan order as
    /// `cards()`, so callers switching to the projection see the
    /// same rows in the same order with a smaller payload.
    private static let summaryColumns = """
        id, language, set_code, set_abbreviation, name, card_type, \
        regulation_mark, collector_number_full, collector_number_numerator, \
        collector_number_denominator, collector_number_numeric, \
        rarity_designation, rarity_icon, foil_type, foil_mask, illustrator, variant_id, \
        functional_card_id, deck_limit_id, localized_name_key, archetype_id, \
        source_provider, image_front, image_foil, image_etch
        """

    func cardSummaries() async throws -> [CardSummary] {
        try await database.dbWriter.read { db in
            try PokemonCardSummaryRecord.fetchAll(
                db, sql: "SELECT \(Self.summaryColumns) FROM pokemon_card WHERE \(AnniversaryCatalogAliases.visibleSQL)"
            ).map(RecordMappers.summary(from:))
        }
    }

    func cardSummaries(set: CardSet) async throws -> [CardSummary] {
        try await database.dbWriter.read { db in
            try PokemonCardSummaryRecord.fetchAll(
                db,
                sql: """
                    SELECT \(Self.summaryColumns) FROM pokemon_card
                    WHERE set_code = ? AND language = ? AND \(AnniversaryCatalogAliases.visibleSQL)
                    """,
                arguments: [set.code, set.language.identifier]
            ).map(RecordMappers.summary(from:))
        }
    }

    func cardSummaries(language: CardLanguage) async throws -> [CardSummary] {
        try await database.dbWriter.read { db in
            try PokemonCardSummaryRecord.fetchAll(
                db,
                sql: "SELECT \(Self.summaryColumns) FROM pokemon_card WHERE language = ? AND \(AnniversaryCatalogAliases.visibleSQL)",
                arguments: [language.identifier]
            ).map(RecordMappers.summary(from:))
        }
    }

    func cardSummaries(variantIDs: [String]) async throws -> [CardSummary] {
        guard !variantIDs.isEmpty else { return [] }
        // Chunked to stay well under SQLite's bound-parameter limit
        // even for a whole-collection lookup; chunks are concatenated
        // in input order, rows inside a chunk in catalog scan order.
        let chunks = stride(from: 0, to: variantIDs.count, by: 500).map {
            Array(variantIDs[$0 ..< min($0 + 500, variantIDs.count)])
        }
        return try await database.dbWriter.read { db in
            var summaries: [CardSummary] = []
            for chunk in chunks {
                let placeholders = Array(repeating: "?", count: chunk.count).joined(separator: ", ")
                let records = try PokemonCardSummaryRecord.fetchAll(
                    db,
                    sql: "SELECT \(Self.summaryColumns) FROM pokemon_card WHERE id IN (\(placeholders))",
                    arguments: StatementArguments(chunk.map { $0 as DatabaseValueConvertible? })
                )
                summaries.append(contentsOf: records.map(RecordMappers.summary(from:)))
            }
            return summaries
        }
    }

    func catalogLanguages() async throws -> [CardLanguage] {
        try await database.dbWriter.read { db in
            try String.fetchAll(db, sql: "SELECT DISTINCT language FROM pokemon_card")
                .map(CardLanguage.init(identifier:))
        }
    }

    // Used by SyncOrchestrator; not part of the Domain protocol surface.
    func upsert(_ cards: [PokemonCard]) async throws {
        try await database.dbWriter.write { db in
            for card in cards {
                try RecordMappers.record(from: card).upsert(db)
            }
            if cards.contains(where: {
                $0.foil != nil || $0.id.contains("__")
            }) {
                try AnniversaryCatalogAliases.consolidateOwnership(in: db)
            }
        }
    }

    func cardCount() async throws -> Int {
        try await database.dbWriter.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM pokemon_card") ?? 0
        }
    }
}

struct GRDBCardOwnershipRepository: CardOwnershipRepository {
    let database: AppDatabase

    func ownerships() async throws -> [CardOwnership] {
        try await database.dbWriter.read { db in
            try CardOwnershipRecord.fetchAll(db).map(RecordMappers.domain(from:))
        }
    }

    func ownerships(for variantIDs: Set<String>) async throws -> [CardOwnership] {
        guard !variantIDs.isEmpty else { return [] }
        let ids = Array(variantIDs)
        return try await database.dbWriter.read { db in
            var ownerships: [CardOwnership] = []
            for offset in stride(from: 0, to: ids.count, by: 500) {
                let chunk = Array(ids[offset ..< min(offset + 500, ids.count)])
                let records = try CardOwnershipRecord.filter(chunk.contains(Column("variant_id"))).fetchAll(db)
                ownerships.append(contentsOf: records.map(RecordMappers.domain(from:)))
            }
            return ownerships
        }
    }

    func ownership(for variantID: String) async throws -> CardOwnership? {
        try await database.dbWriter.read { db in
            try CardOwnershipRecord.fetchOne(db, key: variantID).map(RecordMappers.domain(from:))
        }
    }

    func save(_ ownership: CardOwnership) async throws {
        try await database.dbWriter.write { db in
            try Self.hydrateDerivedPrintingIfNeeded(variantID: ownership.variantID, in: db)
            try RecordMappers.record(from: ownership).upsert(db)
        }
    }

    /// One write transaction for the whole batch: restore/iCloud
    /// apply used to pay a transaction (and WAL checkpoint pressure)
    /// per ownership row.
    func saveAll(_ ownerships: [CardOwnership]) async throws {
        guard !ownerships.isEmpty else { return }
        try await database.dbWriter.write { db in
            for ownership in ownerships {
                try Self.hydrateDerivedPrintingIfNeeded(variantID: ownership.variantID, in: db)
                try RecordMappers.record(from: ownership).upsert(db)
            }
        }
    }

    /// Recheck local quantities inside the same transaction that applies
    /// remote winners; concurrent local edits cannot be overwritten.
    func applyCloudOwnership(upserts: [CardOwnership], deletes: [String], expected: [String: SyncRecordEnvelope]) async throws {
        guard !upserts.isEmpty || !deletes.isEmpty else { return }
        try await database.dbWriter.write { db in
            for id in Set(upserts.map(\.id) + deletes) {
                let prior = expected["ownership:\(id)"]
                let actual = try CardOwnershipRecord.fetchOne(db, key: id).map {
                    try SyncEnvelopeMapper.envelope(ownership: RecordMappers.domain(from: $0), updatedAt: .distantPast).payload
                }
                guard actual == (prior?.isTombstone == false ? prior?.payload : nil) else { throw CloudKitSyncConflict.localChanged }
            }
            for ownership in upserts {
                try Self.hydrateDerivedPrintingIfNeeded(variantID: ownership.id, in: db)
                try RecordMappers.record(from: ownership).upsert(db)
            }
            for id in deletes { _ = try CardOwnershipRecord.deleteOne(db, key: id) }
        }
    }

    /// Recreate a user-derived printing in the same writer transaction as
    /// ownership. This covers restored iCloud ownership on either platform
    /// without requiring a second database, a CSV or explicit per-card rules.
    /// Unknown public IDs stay untouched (ownership is never discarded).
    static func hydrateDerivedPrintingIfNeeded(variantID: String, in db: Database) throws {
        guard let derived = DexDerivedPrinting(variantID: variantID),
              try Bool.fetchOne(db, sql: "SELECT EXISTS(SELECT 1 FROM pokemon_card WHERE variant_id = ?)", arguments: [variantID]) == false else { return }
        let matches = try PokemonCardRecord.filter(Column("variant_id") == derived.baseID).fetchAll(db)
        guard matches.count == 1, let record = matches.first,
              let card = derived.materialize(from: RecordMappers.domain(from: record)) else { return }
        try RecordMappers.record(from: card).insert(db, onConflict: .ignore)
    }

    func deleteOwnership(for variantID: String) async throws {
        try await database.dbWriter.write { db in
            _ = try CardOwnershipRecord.deleteOne(db, key: variantID)
        }
    }

    func deleteOwnerships(for variantIDs: [String]) async throws {
        guard !variantIDs.isEmpty else { return }
        try await database.dbWriter.write { db in
            for variantID in variantIDs {
                _ = try CardOwnershipRecord.deleteOne(db, key: variantID)
            }
        }
    }
}

struct GRDBCardPricingRepository: CardPricingRepository {
    let database: AppDatabase

    func pricing(for variantID: String) async throws -> CardPricing? {
        try await database.dbWriter.read { db in
            try CardPricingRecord.fetchOne(db, key: variantID).map { try Self.safePricing($0, in: db) }
        }
    }

    func pricing(language: CardLanguage) async throws -> [CardPricing] {
        try await database.dbWriter.read { db in
            try CardPricingRecord
                .filter(Column("language") == language.identifier)
                .fetchAll(db)
                .map { try Self.safePricing($0, in: db) }
        }
    }

    func save(_ pricing: [CardPricing]) async throws {
        try await database.dbWriter.write { db in
            for entry in pricing {
                try RecordMappers.record(from: entry).upsert(db)
            }
        }
    }

    /// Fetch only requested price rows, within SQLite’s bind limit.
    func pricing(variantIDs: [String]) async throws -> [CardPricing] {
        let ids = Array(Set(variantIDs))
        guard !ids.isEmpty else { return [] }
        return try await database.dbWriter.read { db in
            var results: [CardPricing] = []
            for offset in stride(from: 0, to: ids.count, by: 500) {
                try Task.checkCancellation()
                let chunk = Array(ids[offset ..< min(offset + 500, ids.count)])
                let rows = try CardPricingRecord.fetchAll(db, keys: chunk)
                results.append(contentsOf: try rows.map { try Self.safePricing($0, in: db) })
            }
            return results
        }
    }

    /// Legacy snapshots retain the provider's raw entries. At the read
    /// boundary, inspect only suspicious snapshots and fetch their exact
    /// identity siblings through a bounded primary-key prefix range.
    /// No writes or additional network requests; ordinary records do not
    /// incur any sibling lookup.
    private static func safePricing(_ record: CardPricingRecord, in db: Database) throws -> CardPricing {
        let pricing = RecordMappers.domain(from: record)
        guard pricing.sourceProvider == .tcgDex,
              CardmarketPrintingSafety.hasSuspectAggregate(pricing.entries) else { return pricing }
        let prefix = pricing.variantID + "__"
        // ASCII backtick follows underscore. This range is precisely the
        // set of IDs starting with base + "__", not a wildcard LIKE.
        let upperBound = pricing.variantID + "_`"
        let siblings = try String.fetchAll(db, sql: """
            SELECT id FROM pokemon_card
            WHERE id >= ? AND id < ? AND source_provider = ? AND language = ?
            """, arguments: [prefix, upperBound, pricing.sourceProvider.rawValue, pricing.language.identifier])
        return siblings.contains(where: {
            CardmarketPrintingSafety.isNamedPromoSibling($0, baseID: pricing.variantID)
        }) ? CardmarketPrintingSafety.quarantine(pricing) : pricing
    }

}
