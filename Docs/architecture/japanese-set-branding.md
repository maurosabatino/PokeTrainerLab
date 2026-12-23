# Japanese expansion branding

The Japanese catalogue uses a distinct expansion wordmark, not a series logo or
an image of a random card. Many Limitless `sets/jp` images are printed set-code
symbols (sometimes only 23 × 15 pixels), not logos.

## Sources and identity

1. The pinned [CardCorpus Japanese set index](https://github.com/cardcorpus/pokemon-card-dataset/blob/eddbb9e207f9717c7b6872d94d7fe607ad30e273/v1/sets/japanese.json) supplies an explicit `logo` image ID, distinct from `symbol`.
   Join by original Japanese title plus full release date or exact code; if
   original titles differ, require a unique existing English display translation
   plus the exact release date. No fuzzy matches. The logo is fetched using
   native URLSession and decoded with ImageIO.
2. The [official Pokémon Japanese product archive](https://www.pokemon-card.com/products/) supplies exact product packaging, joined by title and full date.
3. [Limitless Japanese sets](https://limitlesstcg.com/cards/jp) provide a final
   set-symbol fallback. Split-set codes are source-specific; the alias data is
   checked against the source's published name. Do not equate BW1b, XY8b or XY11b
   across catalogues merely because the strings match.

For every accepted reference, the evidence file records its identity, source
URL, decoded dimensions and SHA-256. A native network denial stops requests to
that CDN. No image bytes are included in Git. The bundled overlay is applied by
`RecordMappers` on read, including for previously installed databases; the card
catalogue and ownership are not changed.

## Regenerate

From the project's root on macOS, with Python 3 and the Xcode toolchain:

```sh
python3 scripts/test-generate-japanese-branding.py
python3 scripts/generate-japanese-branding.py --apply
python3 scripts/generate-catalog-manifests.py
python3 scripts/generate-catalog-manifests.py --check
swift test --package-path PokeTrainerLabData --filter RecoveredCatalogArtworkTests
```

The default ignored cache reuses downloaded source bytes; use `--cache` with an
empty directory for a fresh online verification. `--apply` updates only Japanese
branding in `PokeTrainerLabData/.../Resources/catalog-repair-v1.json`. The
versioned evidence is [`scripts/catalog-evidence/japanese-set-branding-v1.json`](../../scripts/catalog-evidence/japanese-set-branding-v1.json).
Existing verified artwork and the unrelated card/printing and international
branding data are retained.

## Verification (2026-12-23)

- 204 Japanese set records; 189 have verified branding (previously 139).
- 178 records matched and decoded a CardCorpus wordmark in this pass; prior
  verified artwork is also retained. Eight have publisher packaging and three
  have a symbol as their new primary candidate. The final overlay has 183
  Japanese records with a CardCorpus reference first.
- 15 unresolved `CS*` records have repeated Triplet Beat metadata with a date
  inconsistent with the Japanese expansion. They intentionally receive no
  inferred artwork. CP5's source title discrepancy remains a catalogue-data
  issue; only its independently identified set-code symbol is available.
- No changes to card or printing references, international branding, ownership,
  or the snapshot's records. Four generator tests and nine targeted Swift
  Testing tests passed, including six parameterized wordmark checks.

- Release QA: the Japanese catalogue displayed the actual 30th Celebration
  Premium Deck and main-set logos; opening the main set and returning passed
  in 20.513 seconds on the iPhone 17 Pro simulator.
