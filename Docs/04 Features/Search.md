# Feature: Search

**Tab:** Cerca  
**Status:** Shipped (v0.1)

---

## Purpose

Cross-expansion card search with competitive-aware filtering. Find any card by name, type, ability, damage, or gameplay tag across all loaded sets.

---

## User flows

### Search by name

1. User types in the search bar
2. `SearchViewModel.$searchText` debounces input
3. `FilterCardsUseCase` runs against the pre-built `[CardSearchIndex]`
4. Results update in real-time

### Filter by type or tag

1. User taps the filter icon (badge shows active filter count)
2. `SearchFilterSheet` opens (reuses `CollectionFilterBar`)
3. Filters: Format / regulation mark (All [default] / Standard only / Expanded) + Card type (Pokémon/Trainer/Energy) + Trainer subtype + Competitive tags
4. Filters compose via AND logic with any active text query

### View a card

Tap any row → `CardDetailView` (same as Collection)

---

## Search index

The search index is built once at `SearchView` appear via `BuildCardSearchIndexUseCase`. It requires all cards to be loaded — triggers expansion loads if sets haven't been fetched yet.

Each `CardSearchIndex` entry stores:
- Normalized card name (for text matching)
- `CardCategory` (pokemon/trainer/energy + subtype)
- `[CompetitiveTag]` — 33 gameplay tags derived from card text and metadata
- Attack names and ability names (searchable)
- Damage amount and retreat cost (for numeric filters)
- Energy types

### CompetitiveTag derivation

Tags are assigned by `BuildCardSearchIndexUseCase` using keyword matching on card text and source metadata. Examples:

| Tag | Detection logic |
|---|---|
| `hasAbility` | Card has ≥1 `CardRuleBlock.ability` |
| `hasAttack` | Card has ≥1 `CardRuleBlock.attack` |
| `highDamage` | Max attack damage > threshold |
| `drawEngine` | Text matches draw-related keywords |
| `energyAcceleration` | Text matches energy-attach keywords |
| `aceSpec` | Rule mark contains `.aceSpec` |
| `radiant` | Rule mark contains `.radiant` |

---

## Key components

| Component | Role |
|---|---|
| `SearchView` + `SearchViewModel` | Search bar, index build, filter state |
| `SearchFilterSheet` | Filter sheet (wraps `CollectionFilterBar`) |
| `SearchResultRowView` | Row with color-coded type indicator |

---

## Data dependencies

- `CardRepository` — all cards (triggers full expansion loading)
- `BuildCardSearchIndexUseCase` — index construction
- `FilterCardsUseCase` — filter application

---

## Known gaps / TODO

- Format filter is regulation-mark based only: cards without a mark (pre-regulation-mark printings) or with an unknown mark appear only under "All", and ban lists are not modelled yet
- Search index rebuilt on every tab appear if cards are still loading — no incremental update
