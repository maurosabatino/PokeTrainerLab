# ADR-003 — Background-first data loading

**Date:** 2025  
**Status:** Accepted

---

## Context

The full card database across all sets is large (hundreds of expansion JSONs). Loading it synchronously at startup would block the UI for several seconds. Users should be able to browse sets immediately.

---

## Decision

All heavy data loading is background-first:

1. The set index (`index.json`) loads first — this unlocks the Collection tab immediately
2. Expansion JSONs load in the background progressively using `PreloadExpansionMetadataUseCase` (capped at 4 concurrent loads)
3. On-demand loads: opening a specific expansion triggers its JSON load if not yet cached
4. Failures are non-fatal: partial data is acceptable; the app continues with cached or bundled fallback

No UI element blocks on full preload. The set list is usable as soon as the index loads (~1 network request).

---

## Consequences

**Positive:**
- App is usable in under a second on a cold start
- Users can open an expansion before preload completes — on-demand load triggers seamlessly
- Partial failures (one set fails to load) don't crash the experience

**Negative:**
- Search requires all cards to be loaded — `SearchViewModel` must wait for enough sets to be available
- First-run experience on a slow connection may show many sets as "loading" simultaneously
- `MalieRemoteCardRepository.loadedCardsByID` grows unbounded in memory across a session

---

## Alternatives considered

- **Eager full load at startup** — simpler, but unacceptable startup latency with 100+ sets
- **Lazy per-set load on demand** — good for collection browsing but breaks search (which needs all cards)
- **Local SQLite pre-bundled** — fully offline and fast, but requires shipping the full DB in the app bundle and updating it on every set release
