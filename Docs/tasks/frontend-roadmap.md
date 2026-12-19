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
