# Shared, indexed catalogue archive

The Data Swift package is the single source of bundled public catalogue data
for both iOS and macOS. The mutable GRDB data, iCloud, ownership, decks and price
cache are outside this archive. There is no migration of the user database.

```text
PokeTrainerLabData/Sources/PokeTrainerLabData/Catalog/
  index.json
  paper/
    snapshot-manifest-v1.json  # stable filename, schemaVersion 2
    series.json
    international/it-IT/sets/me06.json
    japanese/sets/M6a.json
  artwork/
    international/it-IT/sets/me06.json
    international/en-US/sets/me06.json
    japanese/sets/m6a.json
  pocket/
    sets/C2.json
```

The pretty-printed root index is the discovery entry point. It declares an
archive schema version and deterministic content revision (SHA-256 of the
canonical index without `revision`), `completeGlobalCatalog: false`, physical
set metadata (language, name, series, release date, counts, coverage), per-set
artwork descriptors and Pocket metadata with original source provenance. Every
payload descriptor includes a relative path, byte count and SHA-256. No
machine-specific absolute paths or timestamps. Paper's existing integrity
manifest is referenced and still used by the transactional seed. Its v2 schema
changes **only** the relative paths; all 388 physical shard bytes are unchanged.

Artwork stays separate from the source records on purpose: exact printing
repairs and English fallbacks must resolve on read even for installed databases.
The original keys and ordered candidate arrays remain unchanged. The English
and localized lookup maps use the same last-hyphen partition on write and read;
no fuzzy matching or truncation of the stored full key. The synchronous mapper
uses a thread-safe, bounded NSCache (512 shards / 8 MiB encoded cost) and hashes
only a newly accessed shard. No network on the mapping path.

The Pocket overview loads metadata and counts only; a destination loads and
validates one set's cards. The old full-catalog repository method remains for
explicit diagnostics. Synthetic ownership and digital/physical identities stay
separate. Existing Malie reprint and Dex crosswalk indices intentionally
remain cross-set indices; Malie finishes are already split per expansion.
Neither is duplicated into the catalogue.

## Regeneration and checks

```sh
python3 -B scripts/catalog_layout.py --check
python3 -B scripts/test-catalog-layout.py --compare-revision 001c14c
python3 -B scripts/generate-catalog-manifests.py --check
swift test --package-path PokeTrainerLabData --filter 'CatalogArchiveTests|CatalogSnapshotReaderTests|CatalogSnapshotSeederTests|RecoveredCatalogArtworkTests|BundledPocketCatalogRepositoryTests'
```

The comparison against the pre-migration commit is a historical losslessness
check, not a forever gate on legitimate future catalogue updates. It compares all
repair/branding/printing arrays, English keys and aliases, localized references,
Pocket metadata and every card, and every physical shard's SHA-256 and count.
It is independent of the model that implemented the migration.

Use the existing generators (updated to target the archive):

```sh
python3 -B scripts/generate-japanese-branding.py --apply
python3 -B scripts/generate-pocket-catalog.py --source-ref 2.15.0
python3 -B scripts/export-catalog-snapshot.py --db "$QA_DIR/catalog.sqlite"
python3 -B scripts/catalog_layout.py --check
```

The optional Live artwork section is partitioned per physical set and contains only immutable official CDN references and verified material selectors. See [the TCG Live audit](tcgl-local-audit.md#native-runtime-integration-italian-physical-catalogue).

The generators rehash the index after writing. Only the affected shard bytes
change; unchanged files are not rewritten. `--import-repair <legacy.json>` is
available for a separately generated repair overlay, and `--migrate-v1` is the
one-time conversion command for the legacy layout. `--refresh-index` rebuilds
the root index after an intentional shard update; `--check` rejects missing or
unlisted files, invalid identities, stale checksums and duplicate lookup keys.
The CLI `validate-catalog-resources` checks the archive and both SPM auxiliary
resource manifests. `validate-catalog-snapshot` validates typed gameplay and
physical card identities as before.

For future remote delivery the index revision and file descriptors enable
per-set change detection. This commit does not introduce a remote fetcher,
trusted signatures, or runtime activation of a partially updated catalogue.

## Initial equivalence, 23 December 2026

- 387 physical set metadata rows, 51,257 records, 388 physical shards including
  the explicitly quarantined orphan. Raw physical shard hashes and series match
  the prior commit exactly.
- 457 artwork shards: 9,382 base repair, 264 branding, 88 exact printing,
  19,699 English artwork entries, 2,480 numeric aliases; all values and ordering
  match. 28 Pocket sets and 4,723 cards, with identical values and ordering.
- All 20 focused Swift tests pass, including the archive integrity, missing-set
  behavior, lazy Pocket overview, warm ownership preservation, tampered-file
  rejection, and late corrupt-shard transactional rollback.

- Optimized Release QA on iPhone 17 Pro simulator: Japanese set wordmarks and
  M6a open/back (22.856 s), Pocket C2 index → grid → Oddish detail → back →
  search 132 (24.965 s), both passed. Screenshots confirmed actual logos,
  unchanged card artwork and counts.

### Reprint and finish browsing

Card detail now projects the existing catalogue into three explicit levels:

- Gameplay identity (the existing archetype / reprint equivalence).
- Numbered printing (`CardPrintingIdentity`: language, set, collector number,
  deck-limit identity and card type). An unnumbered record does not merge
  with another record based only on its name.
- Collectible variant (`CardIdentity.variantID`: an original physical
  catalogue record, including its foil, stamp or other finish).

`CardPrintingGroup.grouped` preserves the input edition order and chooses a
deterministic ordinary representative (regular, then ordinary holo, then
the base record). It never creates or deletes a physical variant. The detail
rail displays one thumbnail per reprint, and the variant rail displays only
the selected printing's variants. The viewer remembers the last variant
selected in a printing, while purchases, ownership and price lookups remain
attached to the exact physical variant. Fullscreen offers grouped reprint
and variant selectors; its counter and accessibility stepping stay within
the current numbered printing. The comparison picker is grouped by edition.

For example, the Italian Lunatone gameplay family contains MEG 074,
ASC 105 and MEP 004. Each retains its physical variant records, including
existing archive aliases; grouping does not silently merge or delete those.
Only the selected printing's lazy variant rail opts into the verified TCG
Live material previews, at thumbnail size, while catalogue grids and
reprint rails retain their existing lightweight artwork path. There is no
schema migration, ownership rewrite, asset bulk download, or new external
dependency.

The detail's compact collection/sheet controls and fullscreen variant chips
use SwiftUI's native `glass` / `glassProminent` button styles, grouped in
`GlassEffectContainer`. Labels use intrinsic widths rather than equal-width
opaque bars, while the control area remains at least 44 points high.

### Anniversary expansion sections

The International 30th Anniversary and Classic Collection remain independently numbered physical catalog sets. The expansion catalog groups them into one entry when both sections exist for the same language and series. The detail selector navigates between physical sections; collection ownership, binder slots, price IDs and individual printing identities remain unchanged. No database migration or destructive rebuild is required.
