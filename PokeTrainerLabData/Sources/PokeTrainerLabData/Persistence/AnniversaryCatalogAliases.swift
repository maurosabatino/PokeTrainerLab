import Foundation
import GRDB
import PokeTrainerLabDomain

/// The pre-fix TCGdex mapper expanded one stamped printing into three rows
/// in 30th Celebration. Only the exact old suffixes, beside an updated primary
/// for the same card and artwork, are aliases. Keep their catalog records
/// addressable by ID for old decks, price history and collection references.
enum AnniversaryCatalogAliases {
    static let isAlias = """
        pokemon_card.set_code = '30th'
        AND lower(pokemon_card.source_provider) = 'tcgdex'
        AND (
            (pokemon_card.foil_type = 'holo' AND substr(pokemon_card.id, -6) = '__holo')
            OR (pokemon_card.foil_type = 'normal+stamp-30th-anniversary'
                AND substr(pokemon_card.id, -31) = '__normal+stamp-30th-anniversary')
        )
        AND EXISTS (
            SELECT 1 FROM pokemon_card AS primary_card
            WHERE primary_card.id = substr(pokemon_card.id, 1, instr(pokemon_card.id, '__') - 1)
              AND primary_card.language = pokemon_card.language
              AND primary_card.set_code = pokemon_card.set_code
              AND lower(primary_card.source_provider) = lower(pokemon_card.source_provider)
              AND primary_card.collector_number_numerator = pokemon_card.collector_number_numerator
              AND primary_card.deck_limit_id = pokemon_card.deck_limit_id
              AND primary_card.foil_type IN ('normal+stamp-30th-anniversary', 'holo+stamp-30th-anniversary')
              AND primary_card.image_front = pokemon_card.image_front
              AND primary_card.image_foil IS pokemon_card.image_foil
              AND primary_card.image_etch IS pokemon_card.image_etch
        )
        """

    static let visibleSQL = "NOT (COALESCE((\(isAlias)), 0))"
    static var visible: SQL { SQL(sql: visibleSQL) }

    /// GRDB calls this inside a write transaction. Rewrite only ownership
    /// counters, preserving their language split, then delete the old counters
    /// in the same commit. A retry or reopening cannot add them twice.
    static func consolidateOwnership(in db: Database) throws {
        let pairs = try Row.fetchAll(db, sql: """
            SELECT pokemon_card.id AS alias_id, pokemon_card.language AS catalog_language,
                   substr(pokemon_card.id, 1, instr(pokemon_card.id, '__') - 1) AS primary_id
            FROM pokemon_card JOIN card_ownership ON card_ownership.variant_id = pokemon_card.id
            WHERE \(isAlias)
            """)
        let byPrimary = Dictionary(grouping: pairs) { row -> String in row["primary_id"] }
        for (primaryID, aliases) in byPrimary {
            guard let first = aliases.first else { continue }
            let language: String = first["catalog_language"]
            let aliasIDs: [String] = aliases.map { $0["alias_id"] }
            let records = try CardOwnershipRecord.fetchAll(db, keys: aliasIDs + [primaryID])
            var counts: [String: Int] = [:]
            for record in records {
                let ownership = RecordMappers.domain(from: record)
                if ownership.copiesByLanguage.isEmpty {
                    counts[language, default: 0] = counts[language, default: 0].saturatedAdding(ownership.copiesCount)
                } else {
                    for (identifier, count) in ownership.copiesByLanguage {
                        counts[identifier, default: 0] = counts[identifier, default: 0].saturatedAdding(count)
                    }
                }
            }
            // Never replace an out-of-range aggregate with a smaller value.
            var sum = 0
            guard counts.values.allSatisfy({ count in
                let (next, overflow) = sum.addingReportingOverflow(count)
                sum = next
                return !overflow && count < Int.max
            }) else { continue }
            if sum > 0 {
                let ownership = CardOwnership(variantID: primaryID, copiesByLanguage: counts)
                try RecordMappers.record(from: ownership).upsert(db)
            }
            for aliasID in aliasIDs {
                _ = try CardOwnershipRecord.deleteOne(db, key: aliasID)
            }
        }
    }
}
