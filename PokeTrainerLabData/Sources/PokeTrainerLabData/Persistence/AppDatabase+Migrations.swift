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
            try db.create(table: "series") { table in
                table.primaryKey("id", .text)
                table.column("name", .text).notNull()
                table.column("number_of_set", .integer).notNull().defaults(to: 0)
                table.column("sort_order", .integer).notNull()
            }

            try db.create(table: "card_set") { table in
                table.primaryKey {
                    table.column("code", .text).notNull()
                    table.column("language", .text).notNull()
                }
                table.column("name", .text).notNull()
                table.column("abbreviation", .text).notNull()
                table.column("records_count", .integer).notNull()
                table.column("total_count", .integer).notNull().defaults(to: 0)
                table.column("release_date", .text)
                table.column("legal_standard", .integer).notNull().defaults(to: 0)
                table.column("legal_expanded", .integer).notNull().defaults(to: 0)
                table.column("resource_path", .text).notNull().defaults(to: "")
                table.column("hash", .text).notNull().defaults(to: "")
                table.column("logo_url", .text)
                table.column("symbol_url", .text)
                table.column("series_id", .text).notNull()
                table.column("sort_order", .integer).notNull().defaults(to: 0)
            }
            try db.create(
                index: "card_set_series_id",
                on: "card_set",
                columns: ["series_id"]
            )

            try db.create(table: "pokemon_card") { table in
                table.primaryKey {
                    table.column("id", .text).notNull()
                    table.column("language", .text).notNull()
                }
                table.column("set_code", .text).notNull()
                table.column("set_abbreviation", .text).notNull().defaults(to: "")
                table.column("name", .text).notNull()
                table.column("card_type", .text).notNull()
                table.column("regulation_mark", .text)
                table.column("collector_number_full", .text).notNull()
                table.column("collector_number_numerator", .text).notNull()
                table.column("collector_number_denominator", .text).notNull().defaults(to: "")
                table.column("collector_number_numeric", .integer)
                table.column("rarity_designation", .text)
                table.column("rarity_icon", .text)
                table.column("foil_type", .text)
                table.column("foil_mask", .text)
                table.column("variant_id", .text).notNull()
                table.column("functional_card_id", .text).notNull()
                table.column("deck_limit_id", .text).notNull()
                table.column("localized_name_key", .text).notNull()
                table.column("archetype_id", .text)
                table.column("source_provider", .text).notNull()
                table.column("image_front", .text)
                table.column("image_foil", .text)
                table.column("image_etch", .text)
                table.column("pokemon_details_json", .text)
                table.column("trainer_details_json", .text)
                table.column("energy_details_json", .text)
                table.column("rule_marks_json", .text).notNull().defaults(to: "[]")
                table.column("rules_json", .text).notNull().defaults(to: "[]")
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

            try db.create(table: "card_ownership") { table in
                table.primaryKey("variant_id", .text)
                table.column("copies_count", .integer).notNull().defaults(to: 0)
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

        migrator.registerMigration("v2") { db in
            // `card_ownership.updated_at`: per-row last-write timestamp for
            // iCloud sync conflict resolution (assessment P1.8).
            // Existing rows backfill to the epoch, not to migration time:
            // their real age is unknown, and unknown must lose against any
            // real edit on another device instead of looking freshly edited
            // on whichever device happens to migrate last.
            try db.alter(table: "card_ownership") { table in
                table.add(column: "updated_at", .datetime)
                    .notNull()
                    .defaults(to: Date(timeIntervalSince1970: 0))
            }
            try db.create(
                index: "card_ownership_updated_at",
                on: "card_ownership",
                columns: ["updated_at"]
            )
        }

        return migrator
    }
}
