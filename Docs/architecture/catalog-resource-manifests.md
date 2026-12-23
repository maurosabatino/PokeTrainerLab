# Shared local catalogue resource manifests (v1)

The iOS application and macOS data CLI use the same local SPM resources. The [shared archive index](catalog-archive.md) now owns paper, artwork and Pocket data; this manifest is for auxiliary flattened indexes and Malie finishes.
This vertical adds an explicit integrity/shape validation boundary, not a
new complete offline collection catalogue. It never uses an LLM or network
and does not touch the mutable user database.

## Regenerate and verify

From the repository root, after any bundled JSON artwork/identity update:

```sh
python3 scripts/generate-catalog-manifests.py
python3 scripts/generate-catalog-manifests.py --check
python3 scripts/test-generate-catalog-manifests.py
swift run --package-path PokeTrainerLabData PokeTrainerDataCLI validate-catalog-resources
swift test --package-path PokeTrainerLabDomain --filter CatalogResourceManifestTests
```

The generator hashes the exact file bytes, detects duplicate JSON keys,
validates schema family/version and basic payload shapes, sorts logical paths,
rejects unclassified files/duplicate flattened names and missing known primary
resources, and writes atomic, byte-deterministic manifests. It does not
rewrite catalogue payloads. `--check` refuses a stale manifest without writes.

Generated files (both already processed by their own package resource target):

- `PokeTrainerLabData/Sources/PokeTrainerLabData/Resources/catalog-resource-manifest-v1.json`
- `PokeTrainerLabDomain/Sources/PokeTrainerLabDomain/Resources/catalog-resource-manifest-v1.json`

Both use the same contract:

| Field | Meaning |
| --- | --- |
| `schemaVersion` | Manifest envelope version, currently 1 |
| `bundle` | Exact SPM bundle owner |
| `completeGlobalCatalog` | Always false; never implies worldwide coverage |
| `resources[].path` | Relative source path; no absolute/path traversal |
| `resources[].bundleName` | Flattened SPM resource name |
| `resources[].schema` / `schemaVersion` | Domain-specific payload family and supported contract version |
| `resources[].kind` | `overlay`, `index`, or `scopedSnapshot` |
| `resources[].size` / `sha256` | Exact byte count and SHA-256 digest |

Artwork/finish/branding fixes are **overlays**, reprint/import/species names
are **indices**, and Pocket is a **scoped snapshot**. Pocket does not imply a
complete worldwide paper TCG catalogue. The old map-only Malie and species
files have no embedded version, so schema version 1 describes our validator
contract, not an asserted upstream schema revision. For versioned payloads the
validator checks the embedded `schemaVersion` too.

`CatalogResourceManifest.validate` is shared in Domain; Data exposes the
composite `CatalogResourceValidation.validateBundledCatalog()`. The CLI calls
this exact API and verifies both real `Bundle.module` resources, including
missing/unlisted resources, bytes, payload shapes and bundle ownership. An iOS
diagnostic can call the same API off the UI thread; no unconditional startup
work was added or tested here. A failed validation should keep the last known
good data and report the error rather than activate mixed resources.

A future remote stage can supply the same manifest and a staged `read` closure
for verification before atomic activation. This version does not implement a
remote fetcher, publisher signature, remote trust or atomic runtime switching;
SHA-256 detects mismatched bytes, not a malicious manifest. Verification of
content integrity does not prove complete upstream card coverage, imagery
availability, exact printing identity, legal status, or pricing. Those remain
separate source and QA contracts.
