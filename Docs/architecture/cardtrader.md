# CardTrader Zero prices — bring your own token (BYOK)

CardTrader prices are **opt-in, off by default**, and run on a JWT the user
creates on their own CardTrader account and pastes in Settings. The app
ships no token and no CardTrader account: no developer cost, no shared
quota, and no request at all while the toggle is off.

## API surface used

Base `https://api.cardtrader.com/api/v2`, token only in the
`Authorization: Bearer` header (never in a URL, log, error, backup, export,
or iCloud payload):

- `GET /info` — token validation when saving in Settings and on demand.
  A token CardTrader rejects (401/403) is never saved.
- `GET /marketplace/products?blueprint_id=&language=` — offers for one
  blueprint. Zero eligibility is `user.can_sell_via_hub`; condition and
  language come from `properties_hash` (`condition`, `pokemon_language`);
  price is `price.cents` + `price.currency`. Only EUR offers are ranked —
  other currencies are counted, never converted with an invented rate.
- `GET /expansions` and `GET /blueprints/export?expansion_id=` — blueprint
  mapping (below).

## Honesty constraints

- **Cache**: CardTrader may serve marketplace data cached for up to
  24 hours. Quotes carry `fetchedAt`, the UI shows it with the cache
  disclaimer, and nothing is ever labelled "live". On top of that the app
  caches quotes on device for 6 hours (explicit refresh bypasses the
  device cache, not CardTrader's).
- **No delivery times**: the API does not expose them. No type models one
  and the UI says so wherever a Zero price appears. Slow-seller filtering
  (e.g. "3+ weeks") is therefore impossible via API and is not claimed.
- **Fees excluded**: shipping and Zero hub fees are not in the payload;
  minima and deck costs say so.
- **Rate limits**: documented 10/s marketplace, 200/10s total. The client
  actor serializes requests with minimum spacing (0.2s marketplace, 0.06s
  overall), caches quotes/expansions/blueprints, and backs off on HTTP 429
  honouring a short `Retry-After`; a long one is reported, not waited out.

## Blueprint mapping (TCGDex -> CardTrader)

No mapping table is shipped or invented. Resolution is prudent and
declared:

1. Expansions are shortlisted by normalized set code / abbreviation / set
   name (max 3 exports fetched). No shortlist: `notFound`, no price.
2. Inside those expansions, normalized card name must match exactly
   (diacritics/punctuation folded).
3. When blueprints carry collector numbers, the normalized number must
   match too. A unique survivor is stored as an `automatic` mapping;
   several survivors (foil/version variants) are `ambiguous` and the user
   picks the printing in card detail or the watchlist — that pick is
   stored as `userConfirmed` and never re-asked.
4. When the export carries no collector numbers, a unique name match in
   the set-matched expansion is automatic (flagged as number-less in the
   domain result); several are ambiguous.

Limits, honestly: expansion codes/names can differ between TCGDex and
CardTrader (localized set names, promos, special sets), so some cards will
stay unmapped or need confirmation; blueprint `version` strings are shown
verbatim to help the user choose. Removing the token in Settings also
deletes mappings and the quote cache.

## Where prices appear

- **Card detail**: Zero minimum for the Settings language/condition beside
  the Cardmarket cache, with seller, offer counts, fetch time, and the
  cache/no-delivery disclaimers; mapping confirmation inline.
- **Watchlist**: Zero minimum beside the Cardmarket cached price after the
  same user-started refresh; below-threshold badge and opt-in local
  notification with its own last-notified price (sources never suppress
  each other). No background polling.
- **Shopping list + deck detail gap**: explicit "calculate from Zero
  offers" — missing copies bought cheapest-first across Zero offers
  respecting quantities; unpriced, partially covered, ambiguous, and
  failed lines are counted and declared, never estimated.

## Legal note (action before App Store)

Public CardTrader API terms for third-party app use were **not found** in
public documentation as of 2026-12-18. The BYOK shape (each user, their own
token, their own account, read-only) is the most defensible reading, but
before App Store release Mauro should confirm with CardTrader that this
use is allowed, and keep the feature behind the opt-in toggle until then.
This note is also in the PR #14 body.

## Architecture

- Domain (`Models/Prices/CardTrader.swift`, `UseCases/Prices/`): typed
  preferences/offer/quote/error, provider/token/mapping/cache protocols,
  Zero-minimum + deck-cost + watch evaluation + blueprint matcher use
  cases. No closure-parameterized logic.
- Data (`Infrastructure/CardTrader/`): `CardTraderClient` actor with
  injectable transport/clock/sleeper, tolerant DTOs, UserDefaults mapping
  and quote-cache stores (public data only).
- App: `CardTraderWorkspace` environment (nil-safe), Keychain token store
  in its own service namespace, Settings section, shared
  `CardTraderQuoteView`/`CardTraderDeckCostView` so honesty copy exists
  once.
