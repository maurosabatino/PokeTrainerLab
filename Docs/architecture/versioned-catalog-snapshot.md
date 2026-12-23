# Versioned local paper catalogue snapshot (v1)

The repository now contains public catalogue records as compact JSON, in the
Data SPM `Catalog/paper/` directory, copied as a directory resource on iOS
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

`Catalog/paper/snapshot-manifest-v1.json` declares language scope, explicitly
false global completeness, per-shard SHA-256, byte length, count, actual
unique collector numbers versus expected set count, and coverage category.
The v2 physical path layout is described in [Shared indexed catalogue](catalog-archive.md). `series.json` contains series metadata and each `international/<locale>/sets/<code>.json` or `japanese/sets/<code>.json` contains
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

## Cold-start seed integration

`CatalogSnapshotReader.bundled()` is portable. `validate()` checks the whole
snapshot on demand; `readSeries()`/`readSet()` expose Domain records and use
existing `RecordMappers`, including the separate `RecoveredCatalogArtwork`
overlay resolver. `CatalogSnapshotSeeder.seedBundledIfEmpty(in:)` adds a
concrete initial seed but does not replace the live sync pipeline.

- Warm path: three cheap `EXISTS` catalogue-table tests; if any of the public
  catalogue tables has a row, skip without even opening/hash-scanning the
  bundle. Existing partial or newer catalogue is preserved, not repaired or
  overwritten by a stale snapshot.
- Cold path: recheck the same condition under the exclusive database writer
  transaction. The reader traverses each shard once, validates checksum, size,
  nested typed gameplay, identity, coverage and final aggregate counts, stages
  **raw public records** directly into `series`, `card_set`, `pokemon_card`.
  No roundtrip of artwork overlays into canonical storage, no ownership,
  pricing, deck, account, profile or preference write. Skip orphan metadata
  shard. Any failure/cancellation throws and rolls back all staged rows.
- No database migration or separate preference checkpoint: presence of the
  transactionally committed catalogue is the idempotent checkpoint. Concurrent
  callers recheck under the writer lock. Existing search observation sees one
  committed catalogue revision; no per-card cache invalidation from seed.
- Production startup calls the seeder from the existing nonisolated database
  preparation before creating the dependency container. Decoding/hash checks
  and inserts run inside the GRDB writer, not the MainActor. The existing
  startup loading skeleton remains visible until transaction commit; no
  intermediate incomplete public state becomes observable. Preview in-memory
  creation through `.bundled` remains unchanged.
- Then the existing InitialSync provider metadata refresh runs normally, and
  normal foreground/on-demand downloads remain enabled for partial or missing
  catalogue data. If provider metadata fails but the selected language has
  local sets and cards, the existing explicit partial-catalogue continuation
  action is offered; the user may proceed while source completeness remains
  unknown. No silent global-completion claim and no skip of initial live sync.
- A future warm-update policy must use separately reviewed migration/merge
  logic with exact IDs and provider revision evidence; never bulk overwrite
  existing newer rows or touch user data.

### Verification

Focused SPM tests on the actual 390-file bundle in a fresh in-memory GRDB
store (Mac M4, Debug): cold seed **6.679 seconds**, 31 series, 387 set metadata
records and **50,924 public cards** inserted (333 orphan `ex7` cards excluded).
The second invocation skipped, preserving counts. A populated partial store
with ownership survived unchanged. A fixture with two real subset shards and
an intentionally tampered *last* shard proved rollback of already-staged
series/first-shard writes. All three tests passed. This measures Mac Debug
in-memory transaction latency, not iPhone release or disk startup performance.
The parent integration run must measure actual first-launch UI and verify live
refresh/partial continuation on simulator before release.

```sh
swift test --package-path PokeTrainerLabData --filter CatalogSnapshotSeederTests
```
