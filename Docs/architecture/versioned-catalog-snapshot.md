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
compatibility). All files and structural integrity passed; it returns exit 1
intentionally because 269 legacy Japanese records have gameplay enums with
historical Fairy type not supported by the current Domain codec. The original
verified source JSON is preserved; no type is guessed or stripped. `readSet`
fails closed for an incompatible set and returns nil for orphan metadata.
Runtime compatibility remediation is a separate task, including historical
energy type support and iOS symbols. Tests verify a compatible Italian set
and quarantine behavior plus the known legacy failure; update that regression
expectation after intentional codec remediation.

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
