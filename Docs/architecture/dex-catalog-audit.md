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

## Replay against the actual reprint use case

```sh
swift run --package-path PokeTrainerLabData PokeTrainerDataCLI audit-reprints \
  --input build/DexAudit/audit.json --output build/DexAudit/runtime-reprints.json
```

This seeds the bundled catalog into a fresh in-memory SQLite database, verifies
the same catalog revision and evaluates each review pair through the production
GRDB repository and `FindCatalogPrintingsUseCase` in both directions. The report
is deterministic. It is not a new equivalence algorithm, and no Dex relationships
are used as truths or written into the catalog. Known Malie-agreeing pairs are
already reported separately by the offline audit.

On revision `422cd675`, the 4,934 review pairs yielded:

| Prior witness | Linked both ways | Not linked |
|---|---:|---:|
| Exact raw mechanics | 1,264 | 737 |
| Raw mechanics differ | 96 | 1,852 |
| Insufficient mechanics | 6 | 979 |

There were no asymmetric or missing-endpoint cases in this replay. All 737
non-linked exact-raw matches concern old Italian Pokémon records missing
resistance and previous-evolution fields. Two absent values cannot establish
gameplay equality. For example, the public TCGdex data for Base Set 2 Clefable
specifies Psychic resistance and a previous evolution; the old archived
printing does not. Refresh the missing fields from the authoritative provider,
then rerun the same use case. Do not remove the completeness guard or create
archetype IDs from the local comparison.

## Public coverage of empty Japanese expansions

```sh
python3 -B scripts/test-audit-japanese-empty-sets.py
python3 -B scripts/audit-japanese-empty-sets.py
```

This audit deliberately does not require the Dex files. It checks all empty
Japanese paper shards, not just those with a Dex checklist. It uses exact
title plus code/date and the public CardCorpus roster and text at the pinned
revision. Card identity, source-reported transcription confidence, numeric
stats, attacks, abilities, evolution, weakness and resistance fields are
checked before marking a candidate structurally complete. Structurally
complete does **not** mean verified as an original physical printing or
automatically importable: finish, artwork identity, provenance, source
semantics and card number still need checking. No raw gameplay text is
redistributed by this audit.

At revision `422cd675`, 80 empty sets were checked: 58 had public text
(4,714 entries by roster), three had only roster data (196 cards), and 19
could not be matched unambiguously. Among text-audited sets, 4,243 entries
were structurally complete, 270 lacked text and 201 failed completeness
checks. For example, S4a had 301 structurally complete entries of 330.
The three completely covered rosters are DS, SM0 and SMP2; these make
useful candidates for a first explicitly attributed source adapter.
The complete report with source URL and SHA-256 per set is local in
`build/JapaneseEmptySets/audit.json`.

CardCorpus publishes its dataset under
[CC BY 4.0](https://github.com/cardcorpus/pokemon-card-dataset/blob/eddbb9e207f9717c7b6872d94d7fe607ad30e273/LICENSE).
This does not independently establish rights to underlying Pokémon artwork
or printed text. The tool records metadata and coverage only, and keeps
third-party data cache outside tracked source files.
