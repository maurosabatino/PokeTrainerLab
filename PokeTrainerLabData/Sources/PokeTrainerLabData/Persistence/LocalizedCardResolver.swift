import Foundation
import GRDB
import PokeTrainerLabDomain

struct LocalizedCardResolver: Sendable {
    let fallbackLanguage: CardLanguage
    let mergeStrategy: any CardMergeStrategy

    init(
        fallbackLanguage: CardLanguage = .english,
        mergeStrategy: any CardMergeStrategy = LocalizedFallbackCardMergeStrategy()
    ) {
        self.fallbackLanguage = fallbackLanguage
        self.mergeStrategy = mergeStrategy
    }

    func resolve(_ record: PokemonCardRecord, in db: Database) throws -> PokemonCard {
        let primary = RecordMappers.domain(from: record)
        guard primary.language != fallbackLanguage, primary.rules.isEmpty else { return primary }
        let fallbackRecord = try PokemonCardRecord
            .filter(Column("set_code") == record.setCode
                    && Column("collector_number_full") == record.collectorNumberFull
                    && Column("language") == fallbackLanguage.identifier
                    && Column("rules_json") != "[]")
            .fetchOne(db)
        return mergeStrategy.merge(
            primary: primary,
            fallback: fallbackRecord.map(RecordMappers.domain(from:))
        )
    }

    /// Batch resolve: one fallback query for every record that needs it,
    /// instead of one fetchOne per card (N+1 on full-catalog loads,
    /// performance audit 2026-12-19).
    func resolve(_ records: [PokemonCardRecord], in db: Database) throws -> [PokemonCard] {
        let primaries = records.map(RecordMappers.domain(from:))
        let needingFallback = zip(records, primaries).filter {
            $0.1.language != fallbackLanguage && $0.1.rules.isEmpty
        }
        guard !needingFallback.isEmpty else { return primaries }
        let setCodes = Set(needingFallback.map(\.0.setCode))
        let fallbackRecords = try PokemonCardRecord
            .filter(setCodes.contains(Column("set_code"))
                    && Column("language") == fallbackLanguage.identifier
                    && Column("rules_json") != "[]")
            .fetchAll(db)
        var fallbackByKey: [String: PokemonCard] = [:]
        for record in fallbackRecords {
            fallbackByKey["\(record.setCode)|\(record.collectorNumberFull)"] =
                RecordMappers.domain(from: record)
        }
        return zip(records, primaries).map { record, primary in
            guard primary.language != fallbackLanguage, primary.rules.isEmpty else { return primary }
            return mergeStrategy.merge(
                primary: primary,
                fallback: fallbackByKey["\(record.setCode)|\(record.collectorNumberFull)"]
            )
        }
    }
}
