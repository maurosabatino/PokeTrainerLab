import Foundation
import GRDB

extension AppDatabase {
    /// Every migration identifier, in order. The pre-migration backup
    /// (DatabasePreMigrationBackup) compares the applied set against this
    /// list to decide whether opening the database will migrate it, and a
    /// test asserts the two never drift apart: adding a `registerMigration`
    /// without extending this list fails that test.
    static let migrationIdentifiers = ["v1", "v2", "v3", "v4", "v5", "v6", "v7", "v8", "v9"]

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
        // Debug builds also carry real personal data. Tests that need a
        // fresh database use inMemory or an explicit disposable archive.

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

        migrator.registerMigration("v3") { db in
            // Performance indexes only; no table or column changes. Each
            // one matches a real repository query that previously scanned:
            // - abbreviation + language: deck-import set resolution
            //   (`WHERE abbreviation = ? AND language = ?` on card_set).
            // - language + sort_order: every set list read
            //   (`WHERE language = ? ORDER BY sort_order`).
            // - deck_limit_id + language: printings of one deck identity
            //   (the v1 index covers deck_limit_id alone, then filters).
            // - set_code + language + numerator: collector-number lookup
            //   inside one set after abbreviation resolution.
            // Name search (`LIKE '%...%'`) cannot use a B-tree index and
            // deliberately gets none; it runs over the in-memory search
            // index instead.
            try db.create(
                index: "card_set_abbreviation_language",
                on: "card_set",
                columns: ["abbreviation", "language"]
            )
            try db.create(
                index: "card_set_language_sort",
                on: "card_set",
                columns: ["language", "sort_order"]
            )
            try db.create(
                index: "pokemon_card_deck_limit_language",
                on: "pokemon_card",
                columns: ["deck_limit_id", "language"]
            )
            try db.create(
                index: "pokemon_card_set_lang_number",
                on: "pokemon_card",
                columns: ["set_code", "language", "collector_number_numerator"]
            )
        }

        migrator.registerMigration("v4") { db in
            // Per-language owned copies (ja/en/...). Legacy rows keep
            // '{}' = unspecified, attributed to the catalog language.
            try db.alter(table: "card_ownership") { table in
                table.add(column: "copies_by_language_json", .text)
                    .notNull().defaults(to: "{}")
            }
        }

        migrator.registerMigration("v5") { db in
            // Illustrator credit as a plain column so the lightweight
            // CardSummary projection can carry it (owned-card search by
            // illustrator) without decoding card payloads. Existing
            // rows stay NULL until their set re-syncs; readers treat
            // nil as "unknown", never as an empty credit.
            try db.alter(table: "pokemon_card") { table in
                table.add(column: "illustrator", .text)
            }
        }

        migrator.registerMigration("v6") { db in
            try db.alter(table: "card_pricing") { table in
                table.add(column: "cardmarket_product_ids_json", .text)
            }
        }

        migrator.registerMigration("v7") { db in
            try MalieReprintIndex.backfill(in: db)
            try db.create(index: "pokemon_card_reprint_family", on: "pokemon_card", columns: ["archetype_id", "language"])
        }

        migrator.registerMigration("v8") { db in
            try db.alter(table: "card_pricing") { table in
                table.add(column: "cardtrader_blueprint_ids_json", .text)
            }
        }

        migrator.registerMigration("v9") { db in
            try db.create(table: "catalog_bundle_state") { table in
                table.primaryKey("id", .text)
                table.column("revision", .text).notNull()
            }
        }

        return migrator
    }
}
