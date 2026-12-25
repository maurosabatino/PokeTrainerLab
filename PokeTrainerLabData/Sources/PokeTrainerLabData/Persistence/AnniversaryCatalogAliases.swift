import Foundation
import GRDB
import PokeTrainerLabDomain

/// The pre-fix TCGdex mapper expanded one stamped printing into three rows
/// in 30th Celebration. Only the exact old suffixes, beside an updated primary
/// for the same card and artwork, are aliases. Keep their catalog records
/// addressable by ID for old decks, price history and collection references.
enum AnniversaryCatalogAliases {
    private static let primaryID = "substr(pokemon_card.id, 1, instr(pokemon_card.id, '__') - 1)"

    /// Old syncs could fall back to the English CDN when a localized scan was
    /// absent. Restrict equivalence to the publisher feed's generic card paths;
    /// a distinct product scan or any distinct foil/etch artwork is not proof.
    private static func standardArt(_ table: String) -> String {
        let path = "'/me/30th/' || \(table).collector_number_numerator || '/high.webp'"
        let localized = "substr(\(table).language, 1, instr(\(table).language || '-', '-') - 1)"
        return """
            \(table).image_front IN (
                'https://assets.tcgdex.net/en' || \(path),
                'https://assets.tcgdex.net/' || \(localized) || \(path)
            )
            """
    }

    // The older unknown-finish encoder used the UTF-8 bytes of the
    // normalized "holo" label for the row ID but kept its raw "Holo" foil.
    // Match that exact legacy suffix, not arbitrary __dex_* printings.
    private static let anniversaryAlias = """
        pokemon_card.set_code = '30th'
        AND lower(pokemon_card.source_provider) = 'tcgdex'
        AND (
            (pokemon_card.foil_type = 'holo' AND pokemon_card.id = \(primaryID) || '__holo')
            OR (lower(pokemon_card.foil_type) = 'holo' AND pokemon_card.id = \(primaryID) || '__dex_686f6c6f')
            OR (pokemon_card.foil_type = 'normal+stamp-30th-anniversary'
                AND pokemon_card.id = \(primaryID) || '__normal+stamp-30th-anniversary')
        )
        AND EXISTS (
            SELECT 1 FROM pokemon_card AS primary_card
            WHERE primary_card.id = \(primaryID)
              AND primary_card.id = '30th-' || pokemon_card.collector_number_numerator || '_' || pokemon_card.language
              AND primary_card.language = pokemon_card.language
              AND primary_card.set_code = pokemon_card.set_code
              AND lower(primary_card.source_provider) = lower(pokemon_card.source_provider)
              AND primary_card.collector_number_numerator = pokemon_card.collector_number_numerator
              AND primary_card.deck_limit_id = pokemon_card.deck_limit_id
              AND primary_card.foil_type IN ('normal+stamp-30th-anniversary', 'holo+stamp-30th-anniversary')
              AND (
                  primary_card.image_front = pokemon_card.image_front
                  OR (\(standardArt("primary_card")) AND \(standardArt("pokemon_card")))
              )
              AND primary_card.image_foil IS pokemon_card.image_foil
              AND primary_card.image_etch IS pokemon_card.image_etch
        )
        """

    /// Italian MEP 038 has one plain Holo descriptor in the provider
    /// (same variant id and product id in Italian and English). Before
    /// import understood Holofoil as a finish synonym it could append the
    /// exact hex-encoded Dex label to the same printing's cloned record.
    /// Keep unknown suffixes, other promo numbers and distinct product art.
    private static let charmanderAlias = """
        pokemon_card.id IN ('mep-038_it-IT__dex_686f6c6f666f696c', 'mep-038_it-IT__dex_686f6c6f')
        AND pokemon_card.language = 'it-IT'
        AND pokemon_card.set_code = 'mep'
        AND pokemon_card.collector_number_numerator = '038'
        AND pokemon_card.name = 'Charmander'
        AND lower(pokemon_card.source_provider) = 'tcgdex'
        AND (
            (pokemon_card.id = 'mep-038_it-IT__dex_686f6c6f666f696c' AND lower(pokemon_card.foil_type) = 'holofoil')
            OR (pokemon_card.id = 'mep-038_it-IT__dex_686f6c6f' AND lower(pokemon_card.foil_type) = 'holo')
        )
        AND pokemon_card.foil_mask IS NULL
        AND EXISTS (
            SELECT 1 FROM pokemon_card AS primary_card
            WHERE primary_card.id = 'mep-038_it-IT'
              AND primary_card.language = pokemon_card.language
              AND primary_card.set_code = pokemon_card.set_code
              AND lower(primary_card.source_provider) = lower(pokemon_card.source_provider)
              AND primary_card.name = pokemon_card.name
              AND primary_card.collector_number_numerator = pokemon_card.collector_number_numerator
              AND primary_card.functional_card_id = pokemon_card.functional_card_id
              AND primary_card.deck_limit_id = pokemon_card.deck_limit_id
              AND lower(primary_card.foil_type) = 'holo'
              AND primary_card.foil_mask IS NULL
              AND primary_card.image_front = pokemon_card.image_front
              AND primary_card.image_foil IS pokemon_card.image_foil
              AND primary_card.image_etch IS pokemon_card.image_etch
        )
        """

    /// Legacy descriptor expansion can clone the same stored printing in any
    /// set. Require exact identity, finish, masks and gameplay, plus either
    /// identical artwork or a missing alias front. A distinct print stays visible.
    private static let descriptorAlias = """
        instr(pokemon_card.id, '__') > 0
        AND lower(pokemon_card.source_provider) = 'tcgdex'
        AND lower(pokemon_card.id) = lower(\(primaryID) || '__' || pokemon_card.foil_type)
        AND EXISTS (
            SELECT 1 FROM pokemon_card AS primary_card
            WHERE primary_card.id = \(primaryID)
              AND primary_card.language = pokemon_card.language
              AND primary_card.set_code = pokemon_card.set_code
              AND lower(primary_card.source_provider) = lower(pokemon_card.source_provider)
              AND primary_card.collector_number_numerator = pokemon_card.collector_number_numerator
              AND primary_card.name = pokemon_card.name
              AND primary_card.card_type = pokemon_card.card_type
              AND primary_card.functional_card_id = pokemon_card.functional_card_id
              AND primary_card.deck_limit_id = pokemon_card.deck_limit_id
              AND primary_card.rarity_designation IS pokemon_card.rarity_designation
              AND (primary_card.illustrator IS pokemon_card.illustrator OR pokemon_card.illustrator IS NULL)
              AND lower(primary_card.foil_type) = lower(pokemon_card.foil_type)
              AND primary_card.foil_mask IS pokemon_card.foil_mask
              AND (primary_card.image_front IS pokemon_card.image_front OR pokemon_card.image_front IS NULL)
              AND primary_card.image_foil IS pokemon_card.image_foil
              AND primary_card.image_etch IS pokemon_card.image_etch
              AND primary_card.pokemon_details_json IS pokemon_card.pokemon_details_json
              AND primary_card.trainer_details_json IS pokemon_card.trainer_details_json
              AND primary_card.energy_details_json IS pokemon_card.energy_details_json
              AND primary_card.rule_marks_json IS pokemon_card.rule_marks_json
              AND primary_card.rules_json IS pokemon_card.rules_json
        )
        """

    static let isAlias = "((\(anniversaryAlias)) OR (\(charmanderAlias)) OR (\(descriptorAlias)))"
    static let visibleSQL = "NOT (COALESCE((\(isAlias)), 0))"
    static var visible: SQL { SQL(sql: visibleSQL) }

    static func canonicalID(for id: String, language: CardLanguage, in db: Database) throws -> String? {
        guard id.contains("__") else { return nil }
        return try String.fetchOne(
            db, sql: """
                SELECT \(primaryID) FROM pokemon_card
                WHERE id = ? AND language = ? AND \(isAlias)
                """,
            arguments: [id, language.identifier]
        )
    }

    /// The same verified catalog predicate is used for sync, browsing and
    /// persistence. A not-yet-materialized Dex printing is evaluated as a
    /// virtual row against the existing primary, without writing the database.
    static func mapping(in db: Database, derived: [PokemonCard] = []) throws -> [String: OwnershipAlias] {
        let rows = try Row.fetchAll(db, sql: """
            SELECT id AS alias_id, language, \(primaryID) AS primary_id
            FROM pokemon_card WHERE instr(id, '__') > 0 AND \(isAlias)
            """)
        var matches: [String: Set<OwnershipAlias>] = [:]
        for row in rows {
            let id: String = row["alias_id"]
            matches[id, default: []].insert(.init(primaryID: row["primary_id"], language: row["language"]))
        }
        for card in derived where matches[card.id] == nil {
            let values = try RecordMappers.record(from: card).databaseDictionary
            let keys = values.keys.sorted()
            let projection = keys.map { "? AS \($0)" }.joined(separator: ", ")
            let args = StatementArguments(keys.compactMap { values[$0] })
            if let primary = try String.fetchOne(db, sql: """
                SELECT \(primaryID) FROM (SELECT \(projection)) AS pokemon_card WHERE \(isAlias)
                """, arguments: args) {
                matches[card.id, default: []].insert(.init(primaryID: primary, language: card.language.identifier))
            }
        }
        return matches.compactMapValues { $0.count == 1 ? $0.first : nil }
    }

    /// On a clean device a legacy derived ID may not be materialized yet.
    /// Resolve only exact absent identifiers to virtual candidates; use the
    /// same SQL evidence, so a real distinct finish is never blocked.
    static func mapping(in db: Database, referencedIDs: Set<String>) throws -> [String: OwnershipAlias] {
        var derived: [PokemonCard] = []
        for id in referencedIDs {
            guard let reference = DexDerivedPrinting(variantID: id),
                  try Bool.fetchOne(db, sql: "SELECT EXISTS(SELECT 1 FROM pokemon_card WHERE variant_id = ?)",
                                    arguments: [id]) == false else { continue }
            let bases = try PokemonCardRecord.filter(Column("variant_id") == reference.baseID).fetchAll(db)
            if bases.count == 1, let base = bases.first,
               let candidate = reference.materialize(from: RecordMappers.domain(from: base)) { derived.append(candidate) }
        }
        return try mapping(in: db, derived: derived)
    }

    /// GRDB calls this inside a write transaction. Rewrite only ownership
    /// counters, preserving their language split, then delete the old counters
    /// in the same commit. A retry or reopening cannot add them twice.
    static func consolidateOwnership(in db: Database) throws {
        let pairs = try Row.fetchAll(db, sql: """
            SELECT pokemon_card.id AS alias_id, pokemon_card.language AS catalog_language,
                   \(primaryID) AS primary_id
            FROM pokemon_card JOIN card_ownership ON card_ownership.variant_id = pokemon_card.id
            WHERE \(isAlias)
            """)
        let byPrimary = Dictionary(grouping: pairs) { row -> String in row["primary_id"] }
        for (primaryID, aliases) in byPrimary {
            guard let first = aliases.first else { continue }
            let language: String = first["catalog_language"]
            let aliasIDs: [String] = aliases.map { $0["alias_id"] }
            let records = try CardOwnershipRecord.fetchAll(db, keys: aliasIDs + [primaryID])
            guard aliases.allSatisfy({ (row: Row) in (row["catalog_language"] as String) == language }) else { continue }
            let mapping = Dictionary(aliasIDs.map { ($0, OwnershipAlias(primaryID: primaryID, language: language)) },
                                     uniquingKeysWith: { first, _ in first })
            // Use the same projection as cloud previews and preserve the
            // source modification time; normalization is not a user edit.
            let projected: [CardOwnership]
            do {
                projected = try OwnershipAliasNormalization(aliases: mapping).projection(records.map(RecordMappers.domain(from:)))
            } catch OwnershipAliasNormalizationError.invalidQuantity { continue }
            if let ownership = projected.first(where: { $0.id == primaryID && $0.isOwned }) {
                try RecordMappers.record(from: ownership).upsert(db)
            }
            for aliasID in aliasIDs {
                _ = try CardOwnershipRecord.deleteOne(db, key: aliasID)
            }
        }
    }
}
