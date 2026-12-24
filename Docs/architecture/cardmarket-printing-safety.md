# Cardmarket: exact printing safety (2026-12-24)

## Reproduction and evidence

A normal SSP Quaxly (TCGdex `sv08-050`) displayed 59.90 EUR from the untyped
price bucket of a cached base printing, even though its other daily average
was 0.05 EUR. The same issue persisted on refresh. The local printing
group has a normal, reverse and Horizons-stamped printing. The source is not
safe to infer a product from the amount alone.

Read the current public TCGdex response and Cardmarket bulk feeds:

```sh
curl -fsS https://api.tcgdex.net/v2/en/cards/sv08-050
curl -fsS https://downloads.s3.cardmarket.com/productCatalog/productList/products_singles_6.json \
  | python3 -c 'import json,sys; print([p for p in json.load(sys.stdin)["products"] if p["idProduct"] in (794316,794947)])'
curl -fsS https://downloads.s3.cardmarket.com/productCatalog/priceGuide/price_guide_6.json \
  | python3 -c 'import json,sys; print([p for p in json.load(sys.stdin)["priceGuides"] if p["idProduct"] in (794316,794947)])'
```

These public responses on 2026-12-24 corroborated the products but **not** an
exact edition/stamp assignment:

| ID | Name, expansion, metacard | TCGdex descriptor | Low | Trend | Daily AVG | Reverse low/trend |
| --- | --- | --- | ---: | ---: | ---: | --- |
| 794947 | Quaxly [Aerial Ace], 5879, 440011 | normal + reverse | 59.90 | 14.34 | 0.05 | absent / zero |
| 794316 | Quaxly [Aerial Ace], 5879, 440011 | normal + Horizons stamp | 0.02 | 0.02 | 0.02 | 0.02 / 0.09 |

[Limitless SSP/50](https://limitlesstcg.com/cards/SSP/50) links to the
V1 Cardmarket printing and displayed 0.02 EUR, but does not publish the
numeric product ID alongside the link. Product pages returned HTTP 403;
no further attempt to bypass access controls. Product-list names and
price-guide numbers alone are inadequate to prove that the edition IDs
are swapped. No correction registry entry or inferred price for Quaxly.

## Scoped safety policy

- For an old base-scoped cached aggregate, only consider quarantine if both
  positive low and trend exceed ten times a positive daily average *and*
  the exact same physical set/number/language group includes a named promo
  stamp (excluding first-edition). The ratio is a conservative signal of
  uncertainty, not a way to estimate price or prove a wrong product.
- New detail responses additionally quarantine a contradictory reverse
  bucket: an ordinary reverse product has no positive reverse statistics,
  while a different product assigned solely to named non-reverse stamp
  rows has positive reverse statistics. Neither product is relabelled.
- Quarantine withholds only the Cardmarket entries and product IDs; TCGplayer
  metrics and independent CardTrader mappings remain. The state is explicit
  (`cardmarketIdentityUnverified`); the existing CM-ID JSON column stores
  `"unverified-printing"` when a quarantined fresh response is saved.
  Older decoders fail closed on that string, other JSON columns are unchanged,
  and explicit valid maps and the existing nested legacy decoder remain supported.
- All GRDB pricing reads (single, language, batched) apply the warm-cache
  check without mutating raw records. Only suspect prices trigger an
  indexed sibling-prefix lookup. Fresh provider returns use the same
  read guard. Normal-vs-reverse detail projection requires a matching
  numeric product when an explicit product map is present.
- No identity, ownership, artwork or database migration. No hardcoded
  product/card-specific repair. Historical observations remain stored;
  the chart's scoped projection omits CM history when that exact current
  printing group is quarantined, or while a named promo group has no current evidence.

The QA simulator snapshot contained 33,227 cache rows. 26 had both price
ratios above ten across all buckets; eight were ordinary price buckets,
and only two also had the named non-first-edition promo
stamp criterion (`ex15-73_it-IT`, `sv08-050_it-IT`). The rule is deliberately
narrow rather than blanket-disabling all stamped/reverse records.
Future fresh responses may reveal additional contradictions. Any suspect
record can be unquarantined by a new consistent provider response; an
independently corroborated product mapping for conflicting source data
remains future work.

## Automated verification

```sh
swift test --package-path PokeTrainerLabData --jobs 2 --filter 'TCGDexCardPricingProviderTests|CardmarketPrintingProductIDsTests'
swift test --package-path PokeTrainerLabDomain --jobs 2 --filter CardMarketPrintingProjectionTests
python3 scripts/test-audit-catalog-metadata.py
```

Tests cover real recorded contradictory identifiers/buckets, contradiction
without a price disparity, cached pre-existing snapshot via the actual GRDB
repository, refresh and round-trip of quarantine, unaffected ordinary
and coherent named products, exact-map mismatch, and current-group-only
history withholding. Test data are compact public metadata fixtures.
