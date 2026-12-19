# Frontend Roadmap

The [product roadmap](../01%20Product/Product%20Operating%20Model.md#roadmap) tracks feature scope, delivery status, and open items. This document describes the foundation and UI milestones. Each milestone should ship in small feature slices: Domain -> Repository -> Mock -> ViewModel -> View -> Preview -> Test.

Status note (2026-12-18, PR #14 `feature/deck-variants`, not merged): the
branch **compiles on Mauro's Mac** (head `b200748`, his "Fix iOS build and
consolidate CardTrader Zero integration" commit). Compilation is not full
verification: zero-warning `make lint` and green tests are **not yet
confirmed**, and functional checks remain — on a Mac, and for
scanner/iCloud/widget/AI/CardTrader on a real device with real keys, plus
Apple Developer portal work for App Group/CloudKit if wanted. Before merge,
remove the old `DesignSystem/` folder with `git rm -r DesignSystem` (outside
every target, beside the SPM package). "Verify on Mac" below means
functional/device verification, no longer compilation.

## 1. Foundation

- Confirm project generation, lint, format, and test workflows.
- Keep `AGENTS.md`, `CLAUDE.md`, and `Docs/` current.
- Stabilize dependency container patterns and preview setup.

## 2. Domain Model And Mock Data

- Define core card, set, ownership, and deck requirement concepts.
- Provide deterministic mock repositories for frontend work.
- Keep card identity explicit for variants, functional cards, deck limits, and localization.

## 3. Base Design System

- Establish reusable tokens, badges, cards, empty states, loading states, and error states.
- Use `CachedAsyncImage` everywhere card art appears.
- Keep components compact and reusable across competitive workflows.
- Studio pulito (PR #14, verify on Mac): semantic `PTLColors` palettes for
  the Studio (default), Album and Arena theme modes, `PTLTypography`,
  floating tab bar, AA contrast token tests. Real rendering, Dynamic Type
  and VoiceOver still need a Mac/device pass.
- UX polish (PR #14, verify on Mac): one shared `PTLStateView` typed state
  surface (empty/error/loading/no-results) on every screen instead of
  ad-hoc `ContentUnavailableView`/bare spinners; onboarding is scrollable
  at large Dynamic Type with the three value rows and 44 pt actions;
  residual hardcoded Italian in Search/Decks (and Collection states) is
  localized in 6 languages.
- Localization QA (PR #14): `tools/verify-l10n.sh` now fails on missing
  keys (multiline and widget included), incomplete languages, placeholder
  drift and bare `%d`, and advises on length-risk labels and orphans;
  TCG glossary and register rules in
  `Docs/architecture/localization-glossary.md` (Portuguese normalized to
  `baralho`; fr `vous` / pt `você` residue declared for a native pass).

## 4. Home Dashboard

- Summarize owned cards, active decks, missing deck cards, recent sets, and useful shortcuts.
- Prioritize fast navigation over marketing-style presentation.

## 5. Binder / Card Pool

- Browse owned cards.
- Update ownership quantities.
- Filter by set, type, rarity, legality, and competitive relevance.
- Surface missing cards for known decks.

## 6. Card Detail

- Show print details, gameplay-relevant text, ownership, set, images, and deck usage.
- Distinguish print-specific and functional-card information.
- One unified Studio pulito layout for all themes (printings, rules and
  prices disclosures, deck usage): Album/Arena no longer switch structure
  (segmented tabs / arena sections removed), only palette and radius.

## 7. Sets

- Browse sets and set completion from a competitive ownership perspective.
- Show cards owned, missing, and relevant for decks.

## 8. Search

- Search across cards and sets.
- Support filters that matter to play: type, energy, stage, trainer category, legality, text, and tags.

## 9. Deck Building Mock

- Create deck lists from mock/local data.
- Compare required quantities with owned quantities.
- Show missing cards and export-friendly summaries.

## 10. Local Persistence

- Persist ownership, preferences, and deck data locally.
- Keep persistence behind repository implementations.
- Use in-memory databases for tests.

## 11. Real Local Dataset

- Integrate a real local Pokémon TCG dataset.
- Map DTOs into stable domain models.
- Keep browsing and search useful offline.

## 12. Card Scanner

- Prototype card recognition or assisted lookup.
- Treat scanning as an input method, not a replacement for search and manual correction.
- Implemented in PR #14, verify on a real device: VisionKit text
  recognition of the printed set abbreviation + collector number, pure
  Domain parser/matcher, explicit confirmation before adding to the
  collection or a deck, manual name/code fallback on unsupported devices,
  the simulator and denied camera permission. OCR tuning on real cards is
  still open.

## 13. Backend / Sync / Prices

- Optional sync for ownership and deck data: implemented opt-in in PR #14
  (CloudKit, off by default, nothing uploaded until enabled); verify
  portal registration, Production schema deploy and two-device behaviour
  before calling it available. See `Docs/03 Architecture/iCloud Sync.md`.
- Keep local-first behavior.
- Cardmarket and TCGplayer prices are available in Card Detail via TCGdex for purchase and trade decisions.

- Release readiness (PR #14, verify on Mac/portal): privacy policy and IP
  disclaimer in repo and Settings (Legal, 6 languages), App Store metadata
  draft with privacy labels and export compliance, screenshot plan,
  TestFlight checklist, version 1.0.0 build 1. Still Mauro's: public
  privacy-policy URL, support email, archive/validation, real screenshots.
- Accessibility (PR #14, verify on device): localized VoiceOver labels and
  combined rows, accessibility Dynamic Type layouts, AA contrast recomputed
  on real token pairs (three light tokens darkened, tests extended),
  Reduce Motion on fullscreen card and copied toast, coherent haptics.
  Real VoiceOver/XXL pass and Accessibility Inspector still open.
- Performance (PR #14, measure on Mac/device): `PerformanceSignpost`
  intervals for search/Pokedex/sync/images, additive GRDB indexes (schema
  v3); nothing was profiled in the development environment, so no win is
  claimed as measured. See `Docs/architecture/performance.md`.
- Data robustness (PR #14, verify on Mac): resilient user-data JSON
  archives (`.bak` on every save, quarantined `.corrupt-*` bytes never
  deleted, explicit error when primary and backup are unreadable, future
  schema versions untouched), pre-migration DB backup, import fuzz tests.
  See `Docs/architecture/data-robustness.md`.
- Newest features (PR #14, verify on Mac/device): descriptive variant A/B
  comparison (side-by-side records, n, Wilson 95%, list diff, no forced
  verdict); purchase plan on the missing-cards list (persisted EUR budget,
  estimates only from Cardmarket prices already stored in the app,
  CardTrader/Cardmarket search links per card, no scraping); personal
  league/tournament calendar (local CRUD, opt-in local reminders, Home
  entry with next event, widget fed by future events; local only, outside
  backup/iCloud); statistics export CSV/PDF via ShareLink with n and
  Wilson interval on every row.

- Deck sharing / personal standings / price watch / photo import (PR #14,
  verify on Mac/device): versioned compressed deck payload
  (`PTLDECK1.<base64url(zlib)>.<crc32>`) rendered as a CoreImage QR only
  when it fits the declared 2,000-character scannable budget, otherwise a
  copyable code with the limit stated; import by VisionKit QR scan
  (device-only) or paste, always through a preview into the existing
  import confirmation. Personal tournament standings (W3/D1/L0, bye as a
  win; tiebreakers points, wins, head-to-head, alphabetical, declared in
  the UI; no invented resistance) persisted in the existing competition
  JSON archive as an optional field. Price watchlist with per-card EUR
  thresholds priced only from the stored TCGDex/Cardmarket cache,
  CardTrader/Cardmarket search links, and opt-in local notifications
  after a user-started refresh (no scraping, no background polling).
  Decklist import from photo with on-device Vision OCR
  (`VNRecognizeTextRequest`, PhotosPicker/camera), editable recognized
  lines plus unrecognized lines shown, then the existing parser; the
  photo never leaves the device.

- CardTrader Zero BYOK (PR #14, verify on Mac/device): opt-in off by
  default, user's own JWT in Keychain only, validated via `GET /info`;
  Zero minimum (language/condition from Settings) in card detail and
  watchlist beside the Cardmarket cache, deck-completion cost from Zero
  offers in shopping list and deck gap, below-threshold local alerts.
  Data may be cached by CardTrader up to 24h and the API exposes no
  delivery times: both declared in UI, never "live". Blueprint mapping
  is prudent (name+number+set), ambiguity needs user confirmation, no
  invented mappings. Public API terms not found: confirm with
  CardTrader before App Store. See Docs/architecture/cardtrader.md.

- Image download policy (PR #14, verify on Mac/device, 2026-12-19):
  before, the offline pipeline downloaded every set's card data and then
  ALL card artwork (unbounded time, cache churn against the 512 MiB LRU).
  Now the default offline payload is card data for every set plus each
  set's logo/symbol (`ImageDownloadPolicy`, branding failure logged, never
  failing the data checkpoint). Card artwork loads on demand for visible
  cards (`CachedAsyncImage` in grid/detail/deck/collection), is prefetched
  only for the set open in Expansion (max 4 concurrent, cancelled on
  leaving, honest progress), and joins the offline pipeline only for sets
  explicitly opted in one by one in Expansion (toggle with size estimate;
  enabling also starts/resumes the pipeline). A legacy pending offline
  request resumes as data + branding only. Settings shows cache occupancy
  split logos/symbols vs card images, opted-in set count, and clearing
  with confirmation (moved out of Debug).

## 14. Roadmap vNext — inverted order chosen by Mauro

Status: **planned, not implemented**. This section records the order Mauro
chose on 2026-12-19. It is a sequence, not a schedule: **no delivery dates
are promised**, and each milestone still ships in small, independently
verifiable feature slices (Domain -> Repository -> Mock -> ViewModel ->
View -> Preview -> Test). The order is deliberate: first the physical
collection becomes trustworthy and findable (v1.1), then testing builds on
owned cards, variants and meta data (v1.2), and only then league day
consumes both (v1.3). One small standalone item jumps the queue before
v1.1 because it depends on none of it.

### Immediate queue — Official decklist PDF

- **Scope:** generate a print/share-ready PDF decklist from a chosen deck
  variant snapshot, in the current official tournament decklist layout:
  Pokémon / Trainer / Energy sections with quantities, card names, set
  abbreviations and collector numbers, section totals and the 60-card
  total, plus the player/event fields the official form requires. Preview
  before sharing/printing; generation works offline from local data.
  Unresolved cards, illegal cards and a non-60 total are surfaced as
  explicit warnings, never silently dropped or "fixed". The template
  version/source it was checked against is recorded in the doc/code, so a
  changed official form is a visible update, not silent drift.
- **Value:** arrive at league/tournament check-in with the list already
  filled in correctly, without transcribing 60 cards by hand or
  reformatting the PTCG Live/Limitless text export.
- **Dependencies:** existing deck export, format validation and immutable
  variant snapshots; on-device PDF rendering and share/print. Before
  calling it "official", the current official form (fields, language,
  layout) must be verified against its source; until then it is a
  decklist PDF, not a compliance claim.
- **Out of scope:** submitting the list anywhere, RK9/Limitless account
  integration, and storing identity documents.

### v1.1 — Collezione profonda (deep collection)

Status: **implemented** (local deep-collection archive, no GRDB
migration; backup included, iCloud moves ownership quantities only
for now — declared in the UI). Device verification still open.

The collection stops being a quantity per printing and becomes a physical
inventory: where each copy lives, how it got there, and what it has been
worth over time.

- **Binder / posizione (binder and position):**
  - Scope: user-defined storage locations (binder, box, deck box) with an
    optional position inside them (page/slot, divider, compartment).
    Owned copies of a printing can be split across locations and moved
    between them; card detail and deck gap analysis can answer "where is
    it", and building a deck produces a pull list grouped by location
    (and a return list afterwards).
  - Value: find and pull the exact copies for a deck in minutes, and put
    them back where they belong, instead of searching every binder.
  - Dependencies: ownership model extended from a single quantity to
    per-location quantities, with backup/iCloud schema versioning and a
    migration that preserves existing quantities (unassigned location).
- **Ledger (acquisition/disposal register):**
  - Scope: an append-only register of collection movements — purchase,
    sale, trade in/out, gift, pull from product, correction — each with
    date, printing, quantity, and optional price/currency, source and
    counterparty note. Ownership quantities reconcile against the ledger;
    corrections are new entries, never silent overwrites of history.
  - Value: "when and for how much did I get this, and what did I trade
    away" stays answerable; inventory discrepancies have an audit trail.
  - Dependencies: binder/position quantities above (a movement can name
    its destination/source location); backup/iCloud coverage of the new
    records. This is a personal register, not investment advice or a
    portfolio product.
- **Price history:**
  - Scope: timestamped price snapshots per printing from the sources the
    app already uses (stored TCGdex/Cardmarket and TCGplayer prices;
    CardTrader Zero minimum when the user enabled that BYOK integration),
    each labelled with source, currency and, where the source provides
    it, language/condition. Card detail shows the history as table/chart;
    any collection total states its coverage (how many copies have a
    price, from which source, as of when).
  - Value: decide buys, trades and sales against the trend of one's own
    cards, not a single possibly stale number.
  - Dependencies: existing price caches and their freshness limits
    (CardTrader data may be cached up to 24h and exposes no delivery
    times); refresh stays user-initiated and inside each source's terms
    and rate limits. Gaps in history are shown as gaps — no interpolated
    or invented prices, no scraping.
- **Sweep scan (batch scanning session):**
  - Scope: a continuous scanning session for a stack of cards: scan,
    queue, confirm or correct each recognition (duplicates called out),
    assign the batch to a binder/position and optionally a ledger entry,
    undo the batch, and resume an interrupted session. Manual
    name/code entry remains the fallback for every card.
  - Value: cataloguing a binder or a new purchase becomes one session
    instead of one card at a time, which is what makes binder/position
    and the ledger realistic to keep up to date.
  - Dependencies: the existing VisionKit scanner and its parser/matcher
    (real-device OCR tuning still open), plus binder/position and ledger
    above as assignment targets. Recognition is always confirmed by the
    user before anything is written.

### v1.2 — Testing lab

Testing becomes a plan with coverage, instead of random games remembered
afterwards.

- **Gauntlet:**
  - Scope: a curated set of opponent archetypes/decklists to test
    against (imported from published meta lists or built manually), a
    target number of games per matchup, and a session view showing
    coverage and results per matchup for the exact deck variant under
    test. Priorities can follow meta share and uncertainty (few games
    played), and every result lands in the existing match tracker.
  - Value: before a tournament, know which relevant matchups are
    actually tested, which are not, and what the record says — with n
    always visible.
  - Dependencies: match tracker with per-variant statistics, meta
    snapshot and decklist import; v1.1 locations help assemble physical
    gauntlet decks/proxies but are not a hard prerequisite.
- **Diff vs meta:**
  - Scope: compare a deck variant against the current meta snapshot and
    published lists of its archetype: inclusion rates per card, cards
    the field plays that this list does not (and vice versa), and tech
    choices, each with sample size, format and sample window stated.
  - Value: see in one screen where the list deliberately deviates from
    the field and where it may simply be behind.
  - Dependencies: Limitless meta data with its declared sample limits,
    archetype matching by name, variant snapshots. Descriptive only: no
    "correct list" verdict, and small samples are labelled as such.
- **AI game review:**
  - Scope: per-match review of a recorded PTCG Live battle log with the
    existing BYOK AI: turning points, sequencing alternatives and
    resource decisions, clearly separating what the log states from what
    the model infers. This is the former backlog item 7.4, now scheduled
    here. The exact payload is previewed and consented per request, as
    with deck coaching; saving a review is opt-in.
  - Value: learn from a specific loss ("at turn 3 there was a better
    line") instead of only from aggregates.
  - Dependencies: battle-log parser (still validated on synthetic
    fixtures — real anonymized logs are needed before trusting the
    review), AI BYOK provider and its privacy terms. Suggestions are
    labelled as model output, never as rules or facts.

### v1.3 — Giorno lega (league day)

One low-friction flow for the day itself, offline-first, usable
one-handed between rounds.

Status: **implemented locally (2026-12-19), not yet compiled on Mac.**
Tournament mode (start from personal calendar or free title, locked
deck variant, per-round table/opponent/archetype/result in a few taps,
running record + end-of-day summary, rounds kept in step with the
match tracker on the locked variant), manual Championship Points
season register (no bundled points table, no official-account reads),
and lent/borrowed cards with return checklist (partial returns,
overdue badge) feeding loan-aware gap analysis and shopping list.
Persistence is one local versioned JSON store in UserDefaults,
retrocompatible on decode, fully offline; not in backup/iCloud.
Declared limits: no round timer/Live Activity, no loan reminder
notifications, Home missing-cards summary stays ownership-based,
personal standings are not auto-fed (pairings stay manual).

- **Modalità torneo (tournament mode):**
  - Scope: start an event day from the personal calendar: lock the deck
    variant being played, then per round record table/pairing note,
    opponent and archetype, result and quick notes in a few taps, with
    running record and standings inputs kept in step with the match
    tracker and personal standings. End of day produces a summary
    (record, matchups, notes) and feeds the existing statistics. Works
    fully offline; a round timer/Live Activity is a possible slice, not
    a commitment.
  - Value: nothing about the day is reconstructed from memory on the
    way home, and per-variant statistics include real tournament games.
  - Dependencies: personal calendar, match tracker, personal standings;
    the immediate-queue PDF for check-in. No automated extraction from
    RK9 or other pairing systems — pairings are entered by hand or not
    at all.
- **CP (Championship Points):**
  - Scope: a season register of Championship Points per event (date,
    event type, placement, points), entered manually, with season total
    and history. If a points table is ever bundled, it is versioned and
    sourced, and any projection is labelled as an estimate from that
    table.
  - Value: season progress and "what do I still need" are visible
    without logging into external accounts.
  - Dependencies: tournament mode events as the natural source of
    entries (manual entries without an event stay possible). The app
    does not read official player accounts and does not claim the
    register matches the official record.
- **Carte prestate (lent cards):**
  - Scope: record cards lent out and borrowed in — printing, quantity,
    to/from whom, for which deck/event, expected return — with a
    return checklist and optional local reminders. Lent copies stay
    owned but are marked unavailable for deck building and gap analysis
    until returned; borrowed copies can complete a deck without
    entering ownership.
  - Value: no card disappears into someone else's deck box, and "can I
    play this on Saturday" accounts for what is physically in hand.
  - Dependencies: v1.1 binder/position and ledger (a loan is a movement
    with a return), gap analysis availability, opt-in local
    notifications.
