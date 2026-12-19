# GRDB Schema

Read this when working on: database schema, records, GRDB queries, migrations.

Schema and migrations live in `PokeTrainerLabData/Sources/PokeTrainerLabData/Persistence/`:
- `AppDatabase.swift` — handle factory (`inMemory()`, `onDisk(at:)`, `eraseAllRows()`)
- `AppDatabase+Migrations.swift` — `v1` schema block + additive `v2` block
  (`card_ownership.updated_at`) + additive `v3` block (performance indexes only)
- `Records.swift` — `Codable` record types
- `RecordMappers.swift` — Record ↔ Domain mappers
- `Repositories.swift` — `GRDBSeriesRepository`, `GRDBCardSetRepository`, `GRDBCardRepository`, `GRDBCardOwnershipRepository`, `GRDBCardPricingRepository`

Database file (production): `~/Library/Application Support/PokeTrainerLab/poketrainerlab.sqlite`
Current migration: **v3** (`v1` catalog/ownership/pricing, `v2` adds
`card_ownership.updated_at`, `v3` adds performance indexes only — no table
or column changes). In DEBUG, `eraseDatabaseOnSchemaChange = true`.
`AppDatabase.migrationIdentifiers` lists every migration in order; the
pre-migration backup compares against it and a test asserts they match.

## Tables (snake_case, exactly as in `v1`)

### `series`
| Column | Type | Notes |
|---|---|---|
| `id` | TEXT PK | |
| `name` | TEXT NOT NULL | |
| `sort_order` | INTEGER NOT NULL | |

### `card_set`
| Column | Type | Notes |
|---|---|---|
| `code` | TEXT | PK composite with `language` |
| `language` | TEXT | PK composite (BCP 47) |
| `name` | TEXT NOT NULL | localised |
| `abbreviation` | TEXT NOT NULL | |
| `records_count` | INTEGER NOT NULL | |
| `total_count` | INTEGER NOT NULL DEFAULT 0 | |
| `release_date` | TEXT | nullable, ISO 8601 |
| `legal_standard` | INTEGER NOT NULL DEFAULT 0 | boolean as 0/1 |
| `legal_expanded` | INTEGER NOT NULL DEFAULT 0 | boolean as 0/1 |
| `resource_path` | TEXT NOT NULL DEFAULT '' | |
| `hash` | TEXT NOT NULL DEFAULT '' | upstream hash for delta sync |
| `logo_url` | TEXT | nullable |
| `symbol_url` | TEXT | nullable |
| `series_id` | TEXT NOT NULL | |
| `sort_order` | INTEGER NOT NULL DEFAULT 0 | |

Indexes: `card_set_series_id` on `(series_id)`,
`card_set_abbreviation_language` on `(abbreviation, language)` (v3),
`card_set_language_sort` on `(language, sort_order)` (v3).

### `pokemon_card`
| Column | Type | Notes |
|---|---|---|
| `id` | TEXT | PK composite with `language` (= `variantID`) |
| `language` | TEXT | PK composite |
| `set_code` | TEXT NOT NULL | |
| `set_abbreviation` | TEXT NOT NULL DEFAULT '' | |
| `name` | TEXT NOT NULL | localised |
| `card_type` | TEXT NOT NULL | `"pokemon"` / `"trainer"` / `"energy"` |
| `regulation_mark` | TEXT | nullable |
| `collector_number_full` | TEXT NOT NULL | e.g. `"001/236"` |
| `collector_number_numerator` | TEXT NOT NULL | |
| `collector_number_denominator` | TEXT NOT NULL DEFAULT '' | |
| `collector_number_numeric` | INTEGER | nullable |
| `rarity_designation` | TEXT | nullable |
| `rarity_icon` | TEXT | nullable |
| `foil_type` | TEXT | nullable |
| `foil_mask` | TEXT | nullable |
| `variant_id` | TEXT NOT NULL | redundant with `id` for query convenience |
| `functional_card_id` | TEXT NOT NULL | |
| `deck_limit_id` | TEXT NOT NULL | |
| `localized_name_key` | TEXT NOT NULL | |
| `archetype_id` | TEXT | nullable |
| `source_provider` | TEXT NOT NULL | `"tcgdex"` / `"malie"` |
| `image_front` | TEXT | nullable |
| `image_foil` | TEXT | nullable |
| `image_etch` | TEXT | nullable |
| `pokemon_details_json` | TEXT | nullable JSON |
| `trainer_details_json` | TEXT | nullable JSON |
| `energy_details_json` | TEXT | nullable JSON |
| `rule_marks_json` | TEXT NOT NULL DEFAULT '[]' | |
| `rules_json` | TEXT NOT NULL DEFAULT '[]' | |

Indexes: `pokemon_card_set_lang (set_code, language)`, `pokemon_card_deck_limit (deck_limit_id)`, `pokemon_card_functional (functional_card_id)`, `pokemon_card_name (name)`, plus v3: `pokemon_card_deck_limit_language (deck_limit_id, language)`, `pokemon_card_set_lang_number (set_code, language, collector_number_numerator)`. Name `LIKE '%…%'` search cannot use a B-tree index; it runs over the in-memory search index.

### `card_ownership`
| Column | Type | Notes |
|---|---|---|
| `variant_id` | TEXT PK | (`variantID` already encodes language) |
| `copies_count` | INTEGER NOT NULL DEFAULT 0 | single counter — no foil/etched split |
| `updated_at` | DATETIME NOT NULL DEFAULT epoch | schema v2; last-write stamp for iCloud sync, epoch = migrated/unknown age |

Index: `card_ownership_updated_at` on `(updated_at)`.

### `card_pricing`
| Column | Type | Notes |
|---|---|---|
| `variant_id` | TEXT PK | same key used by `PokemonCard.id` |
| `language` | TEXT NOT NULL | duplicated for language-scoped lookup |
| `source_provider` | TEXT NOT NULL | currently `"tcgDex"` for TCGDex snapshots |
| `refreshed_at` | TEXT | nullable upstream timestamp |
| `entries_json` | TEXT NOT NULL DEFAULT '[]' | JSON `[CardPriceEntry]` payload |

Index: `card_pricing_language` on `(language)`.

## Migration rule

**Do not add a new `registerMigration` block without explicit user request.** Never edit the shipped `v1`/`v2`/`v3` blocks: schema changes are new additive `registerMigration` blocks with an upgrade test from a populated prior version (DEBUG erases the DB on schema change, which can mask a broken upgrade locally).

`AppDatabaseMigrationTests` seeds a populated v1 database and reopens it through `AppDatabase`, exercising the real v1 -> v3 upgrade (ownership preserved, `updated_at` backfilled to epoch, v3 indexes present, applied migrations equal `migrationIdentifiers`); keep seeding at v1. Before any pending migration runs on a disk database, `DatabasePreMigrationBackup` copies it to `Backups/` beside the database file (see `Docs/architecture/data-robustness.md`). `card_ownership.updated_at` landed as schema v2 (assessment P1.8) for iCloud sync conflict resolution: every ownership write stamps it (repository save, CSV import on real change), sync applies preserve the remote timestamp.
