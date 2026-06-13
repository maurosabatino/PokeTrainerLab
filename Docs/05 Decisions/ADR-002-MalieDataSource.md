# ADR-002 — Malie as primary card data source

**Date:** 2025  
**Status:** Accepted

---

## Context

The app needs a comprehensive, up-to-date database of Pokémon TCG cards including: card text, rules, images, foil variants, set metadata, and TCGL identifiers for deck import resolution.

---

## Decision

Use the Malie CDN (`cdn.malie.io`) as the primary card data source. Data is fetched as JSON files (one per expansion) and cached locally via `FileMalieCacheStore`.

Card identity (`variantID`, `functionalCardID`) maps to Malie's TCGL extension fields (`ext.tcgl.cardID`, `ext.tcgl.archetypeID`).

---

## Consequences

**Positive:**
- Rich structured data: card text, attacks, abilities, images, foil variants in one JSON per set
- TCGL IDs align with PTCGL deck import format, enabling reliable deck resolution
- Static JSON CDN: cacheable, fast, works offline after first load

**Negative:**
- No official API contract — Malie data format may change without notice; mappers (`MalieCardMapper`) would need updates
- No write API — ownership, decks, preferences are app-local only
- Some fields require fragile fallback logic (e.g., `variantID` fallback composite key when `cardID` is absent)
- Energy kind detection relies on keyword matching in card text/tags — brittle for edge cases

---

## Alternatives considered

- **PokéAPI** — public and documented, but lacks TCGL IDs, foil variants, and full card text needed for deck import
- **TCGPlayer / Cardmarket API** — price-focused, not card-data-focused; also requires auth
- **Bundled JSON** — fully offline but requires app updates for new sets; used as mock data only
