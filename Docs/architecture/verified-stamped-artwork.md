# Verified stamped printing artwork and locale fallback

For a known exact edition, lookup first selects its localized printing reference.
If there is none, a verified English reference with the same set, collector
number and complete variant suffix may be used for a Western catalog card.
This is preferred to an unstamped localized base image. The resolved image
language is explicitly English and the fallback does not reuse localized
foil or etch masks. No other variant or Asian printing inherits the reference.

## Evidence: Horizons Quaxly SSP 050/191

The publisher's [release announcement](https://press.pokemon.com/en/releases/Supercharged-New-Pokemon-Trading-Card-Game-Expansion-Scarlet-VioletSur)
confirms the Quaxly promo. The [exact promo page](https://pokumon.com/card/quaxly-050-191-surging-sparks-horizons-stamp-special-print-s2431-en/)
provides an English scan that visually shows Quaxly, SSP EN 050/191, Saboteri,
and the Horizons logo. Full image decode gives 1004×1406 pixels; hash is pinned
in the checked evidence file. The English scan is distinct from the ordinary
front. It does **not** prove the existence of an Italian print, and the actual
promo has a reverse-patterned body while the upstream TCGdex identifier says
normal+stamp-horizons. Keep the stable identifier, do not synthesize logos or
guess optical layers, and treat the source finish discrepancy separately.
The candidate listed as Italian by another site was visibly Quaxwell #051,
so it was discarded. No Italian exact stamped scan was independently verified.

## Replay

From repository root, no changes to paper, ownership, or other variants:

```sh
mkdir -p build/ReleaseArtworkQA
curl --fail --max-time 25 -sS \
  https://media.pokumon.com/card-images/special-print-20261209/0510.webp \
  -o build/ReleaseArtworkQA/0510.webp
sips -s format png build/ReleaseArtworkQA/0510.webp --out build/ReleaseArtworkQA/0510.png
python3 scripts/apply-verified-printing-artwork.py \
  --evidence scripts/catalog-evidence/horizons-verified-printings-20261224.json \
  --assets build/ReleaseArtworkQA
python3 scripts/catalog_layout.py --check
```

The replay validates the pinned source bytes, rejects divergent existing entries
and misqualified edition keys, modifies only the relevant artwork shard, and
rebuilds the verified catalog index. It does not version images.
