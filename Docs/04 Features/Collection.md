# Feature: Collection

**Tab:** Collezione  
**Status:** Shipped (v0.1)

---

## Purpose

Let the user browse their physical card collection organized by expansion set. Support two completion modes: Regular (one copy per slot) and Master (every foil variant).

---

## User flows

### Browse sets

1. App opens → Collection tab selected by default
2. `CollectionView` loads set list from `MalieRemoteSetIndexLoader`
3. Expansion metadata preloads in background (progress indicator in nav bar)
4. Each `CollectionSetCardView` shows: set name, abbreviation, completion percentage (regular + master)
5. User taps set → `ExpansionView`

### Browse expansion

1. `ExpansionView` loads cards for the selected set on appear
2. Default: Regular mode (one slot per collector number), sorted by collector number
3. User can switch to Master mode (all variants, including foils)
4. Filter bar: card type (Pokémon/Trainer/Energy) + competitive tags
5. User taps slot → `CardDetailView`

### Own a card

From `CardDetailView`:
1. Ownership section shows current count per variant
2. `+` increments, `−` decrements (floor 0)
3. Change persists immediately via `UpdateCardOwnershipUseCase` → `FileCardOwnershipRepository`
4. Ownership badge updates in `ExpansionView` on next load

### Bulk own (from expansion)

1. User taps "Seleziona" → selection mode activates
2. Tap slots to select; action bar appears at bottom showing count
3. Tap "Aggiungi alla collezione" → `AddCardsToCollectionUseCase` increments all selected variants by 1
4. Action bar shows loading spinner; dismisses on completion

---

## Key components

| Component | Role |
|---|---|
| `CollectionView` + `CollectionViewModel` | Set list, metadata preload progress |
| `CollectionSetCardView` | Set row with completion bars |
| `ExpansionView` + `ExpansionViewModel` | Card grid with filter/sort/selection |
| `CollectionSlotThumbnailView` | Card slot with variant/ownership badges |
| `CardDetailView` + `CardDetailViewModel` | Full card detail, ownership counter, foil effect |
| `ExpansionViewOptionsSheet` | Display mode, sort mode, filter controls |
| `ExpansionSelectionActionBar` | Bulk add action |

---

## Data dependencies

- `CardRepository` — loads expansion cards
- `CardSetRepository` — loads set index
- `CardOwnershipRepository` — reads/writes ownership
- `ExpansionMetadataCacheStore` — caches computed slot/variant counts
- `ExpansionViewPreferencesStore` — persists display/sort mode per expansion

---

## Known gaps / TODO

- `CollectionSetCardView` uses a placeholder icon instead of a real set icon
- `CollectionView` missing empty state when no sets load
- Foil effect uses `CMMotionManager` — manager lifecycle tied to view appear/disappear
