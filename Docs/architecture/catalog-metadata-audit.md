# Read-only catalog metadata and identity audit

Use this audit to distinguish a complete database import from complete source
coverage. It does not repair catalog rows, change pricing/ownership, access an
iPhone, or copy a database. Python 3 (standard library only) is sufficient.

From the existing repository:

```sh
python3 scripts/test-audit-catalog-metadata.py
python3 scripts/audit-catalog-metadata.py \
  --db "/path/to/QA/poketrainerlab.sqlite" \
  --out build/OvernightAudit/metadata
```

The SQLite input must already exist and is opened with `mode=ro` and
`PRAGMA query_only=ON` inside one read transaction. No personal ownership or
deck data is selected. Outputs are constrained to ignored `build/`.

## Scope and outputs

- **cards.csv**: every variant row, qualified by printed language, with
  deterministic natural collector-number ordering; each Pocket digital ID is
  listed once with both display languages. Includes distinct browsing identity
  and derived-Dex indicator; these are not the same denominator as variants.
- **sets.csv**: every materialized and bundled set; distinct numbered identities,
  declared source counts, first/last naturally sorted numbers, source/DB ID
  parity and derived variant counts.
- **issues.csv**, **issues.jsonl**: exact row-level triage events with severity,
  code, language/set/printing identity, field, sanitized current value, evidence,
  remediation, and false-positive conditions. Evidence includes source URL/status/hash
  for sampled or versioned findings; unprobed URLs are explicitly candidates.
  CSV formula injection is escaped.
- **summary.json**, **SUMMARY.md**, **checkpoint.json**: denominators, distinct
  ID counts, priorities, source checksums and completion status. The report
  compares public ID and 23 metadata-field fingerprints against the verified
  embedded qualified snapshot (artwork is checked by a separate audit).

The qualified physical DB rows are the materialized scope, not the global
catalog. Supported ownership languages absent from the DB are reported as
unassessed. User-specific synthetic Dex variants remain included in the private
local inventory and separated from public provider completeness. They must not
be published in public reports or committed. Pocket is independent of paper,
including signed source IDs for animations. Missing art and logos are deliberately
outside this metadata audit. A missing cached variant price is not the same as
a missing marketplace product: use the per-printing cache coverage separately.

## Reproducible source evidence

The default audit is offline and verifies each paper/Pocket shard against the
versioned index descriptor. It reads the pinned Malie guarded reprint index.
For prior exact-source corroboration (optional, local ignored reports):

```sh
python3 scripts/audit-catalog-metadata.py \
  --db "/path/to/QA/poketrainerlab.sqlite" \
  --out build/OvernightAudit/metadata \
  --prior-jp-audit build/JapaneseEmptySets/audit.json \
  --prior-pocket-audit build/Recovery/pocket-source-audit.json \
  --probe 16
```

`--probe N` permits at most 16 serial TCGdex GETs, exact source set/card IDs
selected from real finding classes, 12-second timeout each and a pause between
requests. There are no retries/bypasses; a 403 or 429 stops the pass. It exports
only selected metadata facts and response hashes, not scans or full rules.
Use `--probe-evidence path/to/probe-progress.json` instead to replay the same
source observations with no network. Prior reports are optional and used only
as qualified evidence: CardCorpus roster/text candidates do not prove official
identity, physical release, or legality; exact TCGdex/independent Pocket counts
show only the identified provider's coverage.

## Severity and repair policy

- **error**: structural or persisted identity/decoder contract violation (for
  example a nested legacy market map incompatible with the current
  `[String: Int]` decoder). A missing set parent is a catalog structural gap;
  it is not proof that the identified regional language printing was ever
  published. Resolve exact regional provenance before creating a set.
- **review**: source/semantic differences, missing meaningful gameplay on
  otherwise ordinary cards, ambiguous classifications, or reused labels.
  Confirm the printed card and the exact source before modifying anything.
- **coverage**: observed missing metadata, possibly legitimate. Nil historical
  rarity, illustrator credit, dex IDs, stage or set release date need source
  evidence. Absent weakness/resistance/retreat/ability/damage/cost is not by
  itself a defect; zero-cost or effect-only attacks and basic Energy are valid.
  Same finish label does not prove a duplicate variant. The English-clause
  check is heuristic and indicates possible fallback, not bad translation.

Prefer deterministic source repair or narrowly targeted cache refresh over
one-off manual rows. Preserve ownership identity and quantities. If the QA
snapshot's IDs and metadata match its embedded manifest exactly, defects in
both may still originate in source/transformation: manifest parity does not
prove completeness.

The audit is intentionally not an automatic migration. It produces evidence
that can be reviewed and reproduced before implementing corrective ingestion,
identity linking, cache compatibility, or source-specific metadata enrichment.

To make a shareable backup after a completed local audit, without DB or network:

```sh
python3 scripts/audit-catalog-metadata.py --archive-only --out build/OvernightAudit/metadata
```

The ZIP excludes all individual derived Dex records, raw rule excerpts, artwork,
ownership/decks and local filesystem paths. The original complete QA diagnostic
remains local, including separately labeled synthetic metadata findings. No
report or ZIP is committed.
