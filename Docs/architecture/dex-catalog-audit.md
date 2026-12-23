# Local catalogue quality audit against Dex

Dex is an optional **comparison source**, never a runtime dependency, catalog
provider or source of redistributed data. The user supplies an already available
local `content/cards` directory. `DEX/` is Git-ignored because the wider folder
can contain personal backups. The audit never opens those backups, account data,
configuration or history. Results and any downloaded public reference JSON stay
under ignored `build/DexAudit/`. Read [Dex terms](https://dextcg.com/terms-of-service)
before considering any use beyond local comparison.

## Run (no LLM, no network for the first stage)

```sh
python3 -B scripts/test-audit-dex-catalog.py
python3 -B scripts/audit-dex-catalog.py --dex-cards DEX/content/cards
```

The script reads the committed, checksummed `Catalog/index.json` and its paper
shards. It records the catalogue revision, SHA-256 of the entire comparison
input (including filenames) and SHA-256 of the existing Dex import crosswalk.
It produces `build/DexAudit/report.md` (human-readable summary) and
`build/DexAudit/audit.json` (review candidates with their evidence). Re-running
on the same bytes yields the same files; no timestamps, no catalogue writes.

## Evidence tiers, not automatic changes

- **International:** only the existing independently generated Dex-to-TCGdex
  crosswalk, exact provider identity or unique numeric-padding alias within the
  same set. A corroborated card needs an artist or species-ID anchor and no
  contradictory type/artist/species evidence. Missing targets, ambiguous numbers,
  uncorroborated metadata and quarantined orphan shards are separate categories.
- **Japanese:** identical set code is a candidate locator, not evidence on its
  own. Require at least five independently comparable card numbers and 95%
  agreement, then require corroboration per physical printing. Preserve the
  empty-set checklist candidates separately. Chinese is inventory-only, not
  merged into Japanese or International.
- **Reprints:** compare undirected pairs only once. Exact existing Malie
  archetype agreement is distinguished from missing IDs, conflicting IDs,
  incomplete gameplay and strict equality of raw same-language mechanics.
  The latter is a diagnostic witness, **not a replacement for the existing
  domain reprint-equivalence implementation**. Text or missing fields can make
  two true reprints differ in the raw comparison. No generated archetype IDs.
- **Variants:** project a limited set of unambiguous finish labels; compare
  those against the existing finish codes. Stamps, editions, region- or
  language-specific distributions and other unmapped variants remain separate.
  A missing/extra finish candidate is not a confirmed missing physical copy.
  In particular, a generic reverse already present may be a pattern awaiting
  improved classification rather than a new printing to add.

## Optional second witness

```sh
python3 -B scripts/test-audit-dex-corroboration.py
python3 -B scripts/audit-dex-corroboration.py \
  --dex-cards DEX/content/cards --sets SV8a S10a M2a S4a
```

This second stage uses the public CardCorpus catalogue pinned to
[`eddbb9e`](https://github.com/cardcorpus/pokemon-card-dataset/tree/eddbb9e207f9717c7b6872d94d7fe607ad30e273/v1).
Only the public Japanese set filenames are requested. Exact set title plus code
or release date, unique printed number, English name and artist/species
corroboration are required before a public finish qualifies. The result
`build/DexAudit/corroboration.json` records the public source revision, exact
URL and SHA-256, with separate statuses for confirmed public finish labels,
identity review, absent/non-explicit labels and possible generic-reverse
reclassification. Public-source agreement is a second witness, not proof of
independent original data ancestry or of every physical printing's existence.
No automatic variants are generated; use original official product information,
printing scans and stable marketplace IDs to verify each proposed correction
before preserving/migrating existing variant IDs and ownership.

Both stages are intentionally excluded from app startup and build ingestion.
They can be run on demand with a new user-supplied snapshot; a missing Dex cache
has no effect on a normal build, DB seed or public catalog regeneration.
