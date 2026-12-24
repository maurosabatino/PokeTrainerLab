# Release 1.0 — targeted artwork remediation

This is a targeted follow-up to [the overnight audit](catalog-audit-2026-12-24.md), not a new whole-catalog coverage measurement. Only public source assets were queried; the paper catalog, local QA and phone databases, and existing ownership identities were not changed.

## Two transient failures now available

The exact URLs already present in the catalog returned HTTP 200 on the retry. Full decode to PNG succeeded; visual inspection confirmed printed Japanese name, set code, and number:

| Variant | Existing source | Dimensions | SHA-256 of returned WebP |
|---|---|---|---|
| SV5K-033_ja-JP | https://assets.tcgdex.net/ja/SV/SV5K/033/high.webp | 600×825 | 04ac9549fc845edb8490d526a4e12bb2d8d23fd8205dd6bf2e9a9b0c11c5da82 |
| SV5K-090_ja-JP | https://assets.tcgdex.net/ja/SV/SV5K/090/high.webp | 600×825 | 514221c609f33bd43596cf7de11e4b8d67beff70df64abd5119251b7dc93f8c6 |

The audit's original classification of both as inconclusive was correct; no overlay is necessary. A reproducible narrow retry from the repository root (images stay in ignored build output):

```sh
out=build/ReleaseArtworkQA
mkdir -p "$out"
for n in 033 090; do
  curl --fail --max-time 25 -sS -w '%{http_code} %{size_download}\n' \
    "https://assets.tcgdex.net/ja/SV/SV5K/$n/high.webp" -o "$out/sv5k-$n.webp" || break
  sips -s format png "$out/sv5k-$n.webp" --out "$out/sv5k-$n.png"
  shasum -a 256 "$out/sv5k-$n.webp"
done
```

A transient failure remains inconclusive, and 401/403/429 are not retried. The timestamped baseline percentage is not revised without the complete audit.

## Deliberately deferred, not blindly filled

- S8 126–129: the bundled rows have shifted names compared with the printed UR cards independently reviewed in the [Fusion Arts checklist](https://japanesepokecards.com/sets/fusion-arts-japanese-card-list/) and [PokeGuardian checklist](https://www.pokeguardian.com/sets/set-lists/japanese-sets/743168_s8-fusion-arts-all-sr-hr-ur-cards). Bundled 126 Training Court, 127 Grass Energy, 128 Fire Energy, 129 Power Tablet; printed 126 Power Tablet, 127 Training Court, 128 Grass Energy, 129 Fire Energy. The image candidates alone do not reconcile the physical identity of existing records. No overlay or ID reassignment is safe until catalog provenance, external IDs, ownership and deck identity are reconciled together.
- web1-032_ja-JP (unlimited): the [unlimited listing](https://pokumon.com/card/pokemon-retransfer-032-048-pokemon-web-ja/) explicitly displays “Image missing” and uses a reference scan ([image](https://media.pokumon.com/card-images/cardcorpus/960/09fd004f018a671f8333a9477a8f304c.avif)) with visible 1st Edition stamp. Existing separately stamped row already has artwork; reusing the reference for unlimited would be wrong.
- MEP Museum, Japanese vintage VS special energies and PMCG1 basic energies: edition, size and rarity-symbol distinctions are unresolved. Do not invent a locale/size, infer a print run from rarity-mark absence alone, reuse an edition scan, or merge rows to improve a statistic. These are deferred for user-driven investigation of actual needed printings.

No unsupported or ambiguous artwork entered the catalog. Remaining coverage must continue to be reported separately from declared worldwide completeness.
