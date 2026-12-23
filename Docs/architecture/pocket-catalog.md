# Pocket catalog: source audit (2026-12-23)

Pocket is a separate digital catalog. Do not mix its printings, ownership,
prices or deck legality with the international physical TCG or Japanese TCG.

## Sources and evidence

- [Official Pocket website](https://tcgpocket.pokemon.com/it-it/): news and
  product information. No complete public card-database API was found.
- [TCGdex Pocket integration](https://tcgdex.dev/it/tcg-pocket): structured,
  localized statistics, images and booster metadata. Series `tcgp`. At the
  audit date the latest listed set was B2a (February 2026). The B2a detail
  lists 129 IT / 131 EN cards, but no image references in either language.
- [pokemon-tcg-pocket-database](https://github.com/flibustier/pokemon-tcg-pocket-database),
  pinned release `2.15.0`: 28 sets, 4,723 distinct set/number pairs, identical
  English/Italian keys and an image filename for each pair. The localized
  names are not evidence of localized card images. License the source data
  appropriately; Pokémon artwork remains the rights holders' material.
- [Limitless Pocket](https://pocket.limitlesstcg.com/cards): 28 sets, same counts
  for every set, including promos. [Limitless developer API](https://docs.limitlesstcg.com/developer.html)
  is for tournament data, not a documented card catalog API.
  [Limitless credits](https://limitlesstcg.com/about) identify Pokémon Zone as
  its Pocket data provider. Use the site for independent count checking, not
  an undocumented or blocked endpoint.

| Source | Sets | Cards |
| --- | ---: | ---: |
| TCGdex IT (reported manifest total) | 11 | 1,522 |
| TCGdex EN (reported manifest total) | 15 | 2,480 |
| Pinned independent roster (actual distinct keys) | 28 | 4,723 |
| Limitless (visible published counts) | 28 | 4,723 |

C2 (Legend of the Silver Ocean / La Leggenda del Mare Argentato) was released
December 16, 2026: 132 cards, numbers 001–132. TCGdex does not list C2. The
independent roster and [Limitless C2](https://pocket.limitlesstcg.com/cards/C2)
agree. Three direct WebP assets linked by the independent site (029, 079,
132) returned HTTP 200 and actual WebP bytes. This sample is **not** a full
online image audit, nor proof that localized artwork exists.

## Repeat the audit

```sh
python3 scripts/audit-pocket-sources.py --source-ref 2.15.0
```

The script compares the actual record keys, detects duplicates and count
mismatches, normalizes promo set aliases, and records the source URLs and
SHA-256 digests. It never writes the application database, sends any personal
collection data, or bulk-downloads images. A newer release can be selected
explicitly. A full artwork audit must separately verify image bytes and
locale, and distinguish temporary failures from genuinely missing artwork.

## Integration design

Use the versioned roster for missing sets/printings and the TCGdex series for
localized fields when the exact Pocket key exists. Match only by canonical
Pocket set code and collector number. Keep localized names distinct from
actual scan language; label English fallback. Preserve booster and rarity
metadata and independent Pocket identity. Keep only the international
physical catalog eligible for the existing deck builder. Never infer moves
or variants from a similarly named physical card. The next acceptance test
is all 132 C2 rows in numeric order, then all 4,723 unique roster keys.

## Expansion branding and series (23 December 2026)

The expansion browser must display expansion logos, never the final card in
an expansion as a proxy for branding. The same pinned roster provides a
published inventory of localized set logos under `dist/images/sets`.
The generator matches canonical set identities (including the provider's
`PROMO-*` aliases), verifies the WebP payload and exact published Git blob
hash, and stores the Italian reference followed by the English fallback.
The 28 sets have 56 verified logo references. The 4,723 card records are
unchanged. Missing branding shows the set code, not an unrelated card.

To refresh only branding without updating cards:

```sh
python3 scripts/generate-pocket-catalog.py --source-ref 2.15.0 --branding-only
python3 scripts/generate-catalog-manifests.py
python3 scripts/generate-catalog-manifests.py --check
swift test --package-path PokeTrainerLabData --filter BundledPocketCatalogRepositoryTests
```

The browser displays season sections newest first, C/B/A. Special sets inherit
the latest season that had started by their release date (so SP1 belongs to C,
as listed by Limitless); the source series value is retained. Promo checklists
follow the regular releases in date order. Filtering applies after grouping
so searching a special set does not change its series. Name sorting remains
available within sections. No physical TCG or ownership data is changed.

The shared [archive index](catalog-archive.md) now stores Pocket set metadata and counts. Opening a set verifies and decodes that single shard.
