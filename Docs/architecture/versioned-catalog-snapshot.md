# Versioned local paper catalogue snapshot (v1)

The repository now contains public catalogue records as compact JSON, in the
Data SPM `CatalogSnapshot/` directory, copied as a directory resource on iOS
and macOS. This is a scoped, incomplete snapshot of the expanded QA source,
not an assertion that all published cards or scans exist.

## Generation (no network, no LLM)

```sh
python3 scripts/export-catalog-snapshot.py --db "$QA_DIR/catalog.sqlite"
python3 scripts/export-catalog-snapshot.py --db "$QA_DIR/catalog.sqlite" --check
python3 scripts/test-export-catalog-snapshot.py
swift run --package-path PokeTrainerLabData PokeTrainerDataCLI validate-catalog-snapshot
swift test --package-path PokeTrainerLabData --filter CatalogSnapshotReaderTests
```

Use a trusted catalogue-only or QA DB snapshot. SQLite opens read-only and
uses one read transaction; only explicitly allowlisted columns of `series`,
`card_set`, and `pokemon_card` are read. The exporter excludes `__dex_` synthetic
variants even when their storage provider says `tcgDex`. It rejects unexpected
providers/IDs, non-public URL hosts, credentials, query strings (including
signed URLs), fragments, ports and nonempty local resource paths. Ownership,
collection, decks, profile, ledger, prices, tokens and raw SQLite are never
exported. Public source JSON detail payloads are normalized as nested objects
rather than double-escaped strings. Actual public upstream images/branding
are references only; no bytes or fallback overlay maps are included.

`CatalogSnapshot/snapshot-manifest-v1.json` declares language scope, explicitly
false global completeness, per-shard SHA-256, byte length, count, actual
unique collector numbers versus expected set count, and coverage category.
`series.json` contains series metadata and `set-<locale>--<code>.json` contains
one exact set and its records. Empty sets are represented, orphan metadata is
an explicit quarantine shard. `atLeastExpected` is a cardinality result, **not**
proof of complete collector identity, exact variants or complete gameplay.
The generator uses sorted records, canonical compact JSON and no timestamp.
For same input the bytes are identical. A changed input produces a new commit;
regenerate in an intentionally clean directory if sets are removed or renamed,
so the exporter never deletes unrecognized files on its own.

## Initial snapshot results

68,296,431 bytes (~65 MiB, 390 JSON files, largest shard 1,040,802 bytes),
51,257 public card records; 387 set metadata rows and 31 series. Coverage:
299 at least expected, 7 below expected, 81 empty, 1 orphan (`ex7`, 333 records)
which has no exact set metadata. 147 synthetic import variants were excluded;
no user-specific identifiers were published. The export and `--check` replay
were byte-identical. All public URL fields were checked by the strict allowlist.

The full Mac CLI validates the packaged snapshot (hash, size, structure,
counts, language/PK and series/set relationships, source policy, typed gameplay
compatibility). The initial audit detected 269 legacy Japanese records with
historical Fairy type not supported by the Domain codec. The historical
`EnergyType.fairy` raw value is now supported by Codables and existing provider
initializers; CardDetail uses the existing `energy-fairy` asset and localized
accessibility label, with a separate Fairy color token. The original source
snapshot bytes were not modified. Re-running the full Mac CLI succeeds with
**0 runtime-incompatible records**. A real SM8b regression test verifies Fairy
Pokémon types and attack costs still decode and map without loss. Unsupported
future gameplay schemas still fail closed in the reader; orphan metadata
remains quarantined. UI switches have been updated, but this pass did not
perform a full Xcode/iPhone build.

## Runtime integration boundary

`CatalogSnapshotReader.bundled()` is portable. `validate()` checks the whole
snapshot on demand; `readSeries()`/`readSet()` expose Domain records and use
existing `RecordMappers`, including the separate `RecoveredCatalogArtwork`
overlay resolver. Nothing is auto-imported into live storage at startup.
Current sync/import behavior remains unchanged. A future bootstrapping use
case should first validate and then upsert existing exact IDs per set through
repo contracts, never duplicate, delete owned rows or replace newer data
blindly. The snapshot can seed an empty catalog DB or be explicitly refreshed
with a migration-aware merge. Actual missing cards, artwork, public source
coverage and rule compatibility still require independent diagnostics.

## Proposed first-launch seed (not activated yet)

1. Add an injected Data-level `CatalogSnapshotSeeder` (single actor/serialized
   operation) and an explicit schema migration for a version/digest checkpoint
   inside SQLite. Read the bundled manifest and validate its bytes/typed cards
   off the main actor. No network or user-account data required.
2. Before initial live metadata sync, ask whether the three catalogue tables
   are empty; seed this cold-start case only. A warm user DB is never replaced,
   emptied, reset or automatically overwritten with an older bundled snapshot.
   If integrity fails, preserve the DB and fall back to current sync.
3. Write only `series`, `card_set`, and `pokemon_card` using exact stored
   identities in one GRDB transaction (bounded shard iteration), skip orphan
   set shards, and record the validated manifest digest in that same transaction.
   Use raw validated records/insertion APIs rather than round-tripping image
   overlays into canonical storage. `INSERT ... ON CONFLICT DO NOTHING` makes
   the operation idempotent and preserves any pre-existing newer rows if a
   concurrent path already populated them. No DELETE or `eraseAllRows`; never
   write ownership, prices, decks, accounts, profile or preferences. Cancellation
   rolls back the transaction, including checkpoint. Invalidate repository
   search cache once after commit, not once per record.
4. InitialSync displays a bundled-data loading state, then opens the catalogue
   after the transaction succeeds. Mark local catalogue readiness distinctly
   from provider sync completeness. Retain the current metadata/live refresh
   path as a background/explicit update, scheduling only missing, partial or
   changed sets rather than re-fetching the entire seeded bundle on every launch.
   Cardinality `atLeastExpected` is not a completeness certificate; verify
   source revision/signature before marking a live sync checkpoint complete.
5. Warm-update policy stays separate: explicit versioned migration/merge using
   provider revision evidence, exact IDs and no blind overwrite of newer data.
   User-owned rows remain authoritative, read overlays from their own resource
   manifests, and existing Dex import resolution can use the seed immediately.

Acceptance tests before enabling the startup path: empty database seed followed
by duplicate invocation produces the same catalog; an existing catalogue and
owned/deck rows are unchanged; malformed/tampered hash or cancellation leaves
no partial writes/checkpoint; orphan and incomplete coverage remain visible;
concurrent seed/live sync serialized; actual app initial launch timing on an
iOS simulator measured without startup MainActor work. No live startup changes
were made by the Fairy/codec task.
