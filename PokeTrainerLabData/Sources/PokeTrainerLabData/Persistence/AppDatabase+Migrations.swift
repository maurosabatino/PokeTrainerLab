import Foundation
import GRDB

extension AppDatabase {
    /// Versioned migrator. Every schema change adds a new `registerMigration("vN")`
    /// block; existing blocks are NEVER edited because once a migration is shipped
    /// it has run on real devices.
    ///
    /// Schema highlights:
    /// - `pokemon_card` has composite PK `(id, language)` — one row per
    ///   (variantID, language) so a Charizard-IT and a Charizard-EN are
    ///   independent rows with independent ownership lineage.
    /// - `card_ownership` keyed on `variant_id` (which already encodes language
    ///   via `_{language}` suffix) — ownership-per-language for free.
    /// - `card_set` keyed on `(code, language)` for the same reason: each
    ///   language has its own localised set row (name, logo, abbreviation, …).
    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        #if DEBUG
        migrator.eraseDatabaseOnSchemaChange = true
        #endif

        migrator.registerMigration("v1") { db in
            try db.create(table: "series") { t in
                t.primaryKey("id", .text)
                t.column("name", .text).notNull()
                t.column("number_of_set", .integer).notNull().defaults(to: 0)
                t.column("sort_order", .integer).notNull()
            }

            try db.create(table: "card_set") { t in
                t.primaryKey {
                    t.column("code", .text).notNull()
                    t.column("language", .text).notNull()
                }
                t.column("name", .text).notNull()
                t.column("abbreviation", .text).notNull()
                t.column("records_count", .integer).notNull()
                t.column("total_count", .integer).notNull().defaults(to: 0)
                t.column("release_date", .text)
                t.column("legal_standard", .integer).notNull().defaults(to: 0)
                t.column("legal_expanded", .integer).notNull().defaults(to: 0)
                t.column("resource_path", .text).notNull().defaults(to: "")
                t.column("hash", .text).notNull().defaults(to: "")
                t.column("logo_url", .text)
                t.column("symbol_url", .text)
                t.column("series_id", .text).notNull()
                t.column("sort_order", .integer).notNull().defaults(to: 0)
            }
            try db.create(
                index: "card_set_series_id",
                on: "card_set",
                columns: ["series_id"]
            )

            try db.create(table: "pokemon_card") { t in
                t.primaryKey {
                    t.column("id", .text).notNull()
                    t.column("language", .text).notNull()
                }
                t.column("set_code", .text).notNull()
                t.column("set_abbreviation", .text).notNull().defaults(to: "")
                t.column("name", .text).notNull()
                t.column("card_type", .text).notNull()
                t.column("regulation_mark", .text)
                t.column("collector_number_full", .text).notNull()
                t.column("collector_number_numerator", .text).notNull()
                t.column("collector_number_denominator", .text).notNull().defaults(to: "")
                t.column("collector_number_numeric", .integer)
                t.column("rarity_designation", .text)
                t.column("rarity_icon", .text)
                t.column("foil_type", .text)
                t.column("foil_mask", .text)
                t.column("variant_id", .text).notNull()
                t.column("functional_card_id", .text).notNull()
                t.column("deck_limit_id", .text).notNull()
                t.column("localized_name_key", .text).notNull()
                t.column("archetype_id", .text)
                t.column("source_provider", .text).notNull()
                t.column("image_front", .text)
                t.column("image_foil", .text)
                t.column("image_etch", .text)
                t.column("pokemon_details_json", .text)
                t.column("trainer_details_json", .text)
                t.column("energy_details_json", .text)
                t.column("rule_marks_json", .text).notNull().defaults(to: "[]")
                t.column("rules_json", .text).notNull().defaults(to: "[]")
            }
            try db.create(
                index: "pokemon_card_set_lang",
                on: "pokemon_card",
                columns: ["set_code", "language"]
            )
            try db.create(
                index: "pokemon_card_deck_limit",
                on: "pokemon_card",
                columns: ["deck_limit_id"]
            )
            try db.create(
                index: "pokemon_card_functional",
                on: "pokemon_card",
                columns: ["functional_card_id"]
            )
            try db.create(
                index: "pokemon_card_name",
                on: "pokemon_card",
                columns: ["name"]
            )

            try db.create(table: "card_ownership") { t in
                t.primaryKey("variant_id", .text)
                t.column("copies_count", .integer).notNull().defaults(to: 0)
            }

            try db.create(table: "card_pricing") { table in
                table.primaryKey("variant_id", .text)
                table.column("language", .text).notNull()
                table.column("source_provider", .text).notNull()
                table.column("refreshed_at", .text)
                table.column("entries_json", .text).notNull().defaults(to: "[]")
            }
            try db.create(
                index: "card_pricing_language",
                on: "card_pricing",
                columns: ["language"]
            )
        }

        return migrator
    }
}
