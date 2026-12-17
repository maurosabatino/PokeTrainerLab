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
            return seriesRecords.compactMap { seriesRecord -> (Series, [CardSet])? in
                let matchingSets = setRecords
                    .filter { $0.seriesID == seriesRecord.id }
                    .map(RecordMappers.domain(from:))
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

    func cards() async throws -> [PokemonCard] {
        try await database.dbWriter.read { db in
            try cardResolver.resolve(PokemonCardRecord.fetchAll(db), in: db)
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
                .fetchAll(db)
            return try cardResolver.resolve(records, in: db)
        }
    }

    func card(id: PokemonCard.ID, language: CardLanguage) async throws -> PokemonCard {
        try await database.dbWriter.read { db in
            // PK is composite (id, language): filter on both so the same id in
            // another language can never be returned non-deterministically.
            guard let record = try PokemonCardRecord
                .filter(Column("id") == id && Column("language") == language.identifier)
                .fetchOne(db)
            else {
                throw CardRepositoryError.cardNotFound(id: id)
            }
            return try cardResolver.resolve(record, in: db)
        }
    }

    func cards(matchingDeckLimitID deckLimitID: String, language: CardLanguage) async throws -> [PokemonCard] {
        try await database.dbWriter.read { db in
            let records = try PokemonCardRecord
                .filter(Column("deck_limit_id") == deckLimitID && Column("language") == language.identifier)
                .fetchAll(db)
            return try cardResolver.resolve(records, in: db)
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
                .fetchAll(db)
            return try cardResolver.resolve(records, in: db)
        }
    }

    // Used by SyncOrchestrator; not part of the Domain protocol surface.
    func upsert(_ cards: [PokemonCard]) async throws {
        try await database.dbWriter.write { db in
            for card in cards {
                try RecordMappers.record(from: card).upsert(db)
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

    func ownership(for variantID: String) async throws -> CardOwnership? {
        try await database.dbWriter.read { db in
            try CardOwnershipRecord.fetchOne(db, key: variantID).map(RecordMappers.domain(from:))
        }
    }

    func save(_ ownership: CardOwnership) async throws {
        try await database.dbWriter.write { db in
            try RecordMappers.record(from: ownership).upsert(db)
        }
    }

    func deleteOwnership(for variantID: String) async throws {
        try await database.dbWriter.write { db in
            _ = try CardOwnershipRecord.deleteOne(db, key: variantID)
        }
    }
}

struct GRDBCardPricingRepository: CardPricingRepository {
    let database: AppDatabase

    func pricing(for variantID: String) async throws -> CardPricing? {
        try await database.dbWriter.read { db in
            try CardPricingRecord.fetchOne(db, key: variantID).map(RecordMappers.domain(from:))
        }
    }

    func pricing(language: CardLanguage) async throws -> [CardPricing] {
        try await database.dbWriter.read { db in
            try CardPricingRecord
                .filter(Column("language") == language.identifier)
                .fetchAll(db)
                .map(RecordMappers.domain(from:))
        }
    }

    func save(_ pricing: [CardPricing]) async throws {
        try await database.dbWriter.write { db in
            for entry in pricing {
                try RecordMappers.record(from: entry).upsert(db)
            }
        }
    }

    /// Rows for exactly these variants (sync delta check): loading the
    /// whole language to compare one set would cost more than the writes
    /// it saves. Callers pass one set's variants, well under SQLite's
    /// bound-parameter limit.
    func pricing(variantIDs: [String]) async throws -> [CardPricing] {
        guard !variantIDs.isEmpty else { return [] }
        return try await database.dbWriter.read { db in
            try CardPricingRecord.fetchAll(db, keys: variantIDs).map(RecordMappers.domain(from:))
        }
    }
}
