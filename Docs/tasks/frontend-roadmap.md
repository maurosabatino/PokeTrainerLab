# Frontend Roadmap

The [product roadmap](../01%20Product/Product%20Operating%20Model.md#roadmap) tracks feature scope, delivery status, and open items. This document describes the foundation and UI milestones. Each milestone should ship in small feature slices: Domain -> Repository -> Mock -> ViewModel -> View -> Preview -> Test.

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

## 13. Backend / Sync / Prices

- Add optional sync for ownership and deck data.
- Keep local-first behavior.
- Cardmarket and TCGplayer prices are available in Card Detail via TCGdex for purchase and trade decisions.
