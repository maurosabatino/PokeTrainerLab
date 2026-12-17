# Performance

State as of PR #14 (performance block). Nothing here was profiled on a
device in the environment that wrote it: timings must be confirmed with
Instruments on Mauro's Mac/device before calling any of this a measured
win. What follows separates what already existed from what changed.

## Already in place before this block

- Search: 180 ms debounce, pre-built `CardSearchIndex`, filtering off the
  main actor (`SearchViewModel`, `FilterCardsUseCase`).
- Lazy rendering: `LazyVGrid`/`LazyVStack`/`List` in Search, Collection,
  Expansion, Pokédex.
- Image cache: 512 MiB disk cap with LRU eviction, 48 MiB / 120-entry
  memory cache, 1600 px decode bound, prefetch capped at 6 concurrent
  background downloads with dedup (`Docs/agents/image-cache.md`).
- Sync: delta writes for series/sets/cards (`HashEqualityDeltaStrategy`);
  only changed rows are upserted.

## Changed in this block

- **Signposts** (`PerformanceSignpost`, Domain): subsystem
  `com.maurosabatino.poketrainerlab`, category `Performance`. Intervals:
  `SearchIndexBuild`, `SearchFilter`, `PokedexBuild`, `PokedexFilter`,
  `SyncMetadata`, `SyncCards`, `ImagePrefetch`, `ImageDownload`. Filter
  that subsystem in Instruments' Points of Interest instrument.
- **GRDB indexes (schema v3, additive only)**: `card_set(abbreviation,
  language)`, `card_set(language, sort_order)`,
  `pokemon_card(deck_limit_id, language)`,
  `pokemon_card(set_code, language, collector_number_numerator)`. Each
  matches a repository query that previously scanned. Name search
  (`LIKE '%…%'`) cannot use a B-tree index and got none on purpose.
- **Pokédex search**: species names are folded once at catalog build
  (`foldedSearchableNames`) instead of per keystroke; the view model
  caches `visibleSpecies` and debounces filtering by 120 ms instead of
  recomputing on every render.
- **Collection**: set search text folded once at load; per-set ownership
  summaries now run with bounded concurrency (4) instead of one task per
  set flooding the GRDB pool.
- **Image cache**: concurrent requests for the same URL coalesce into one
  download (grid + prefetcher). Note the behaviour change: a caller
  cancelling no longer cancels the shared download, so an in-flight
  prefetch finishes and warms the cache even after Stop — bounded by the
  6-download window. Prefetch dedup is first-seen order (deterministic
  resume) and the already-cached probe is one batch actor hop.
- **Sync**: `syncCards` no longer loads every set of the language to find
  one; pricing rows are written only when changed (the last non-delta
  write). Fetching itself is unchanged: TCGDex has no per-card delta
  endpoint in this client, so a set sync still downloads the set and
  skips unchanged writes. A true incremental fetch needs an upstream
  hash/ETag per card, which the current data source does not expose.
- **Performance tests**: `DomainPerformanceTests` measures index build,
  card filter, Pokédex build/filter over a deterministic 6,000-card
  synthetic catalog. No committed baseline: timings are recorded, never
  a hard failure on a slow machine.

## Not done / still open

- No device profiling, no baseline numbers. First Instruments session
  should check `SearchIndexBuild` and `SyncCards` on a full catalog.
- `cardRepository.cards()` still loads the whole catalog for Search and
  Pokédex (by design: both search everything). If catalog size grows
  (more languages), a language-scoped query is the next step.
- Expansion filtering runs synchronously on the main actor per keystroke;
  one set is small (~300 cards), revisit only if profiling says so.
