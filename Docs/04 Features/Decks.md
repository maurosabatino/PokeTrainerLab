# Feature: Decks

**Tab:** Mazzi  
**Status:** Shipped (v0.1 / v0.2)

---

## Purpose

Import, validate, and analyze competitive decks. The app knows what you own and tells you exactly what you're missing to play a list at a tournament.

---

## User flows

### Import a deck

1. User taps "Importa" (toolbar button)
2. `DeckImportView` opens as a sheet
3. User pastes a decklist (PTCGL format or Italian format)
4. `DeckImportViewModel` runs:
   - `ParseDeckImportUseCase` → `[DeckImportLine]`
   - `ResolveDeckImportLinesUseCase` → matches lines to cards by setCode + collectorNumber
   - Name mismatches shown as inline warnings (non-blocking)
   - `BuildDeckFromResolvedImportUseCase` → `Deck`
5. Deck saved via `FileDeckRepository`
6. Sheet dismisses; deck appears in list

### View deck detail

1. Tap deck row → `DeckDetailView`
2. Header section: total cards / 60, Pokémon / Trainer / Energy counts, format picker
3. Validation section: `ValidateDeckUseCase` runs with selected format
   - Green checkmark if valid
   - Red/orange issues if invalid (copy limit exceeded, wrong format, unresolved cards)
4. Gap section: `AnalyzeDeckGapUseCase` — shows missing cards with owned/required counts
5. Card sections: Pokémon / Trainer / Energia lists with illegality badges for current format

### Export a deck

1. Tap "Esporta" (toolbar)
2. `ExportDeckUseCase` serializes to PTCGL format (Italian section labels)
3. Decklist copied to clipboard
4. Toast "Copiato!" confirms

### Delete a deck

Swipe left on deck row → delete.

---

## Deck formats

| Format | Regulation marks | Notes |
|---|---|---|
| Standard | E, F, G, H, I | Current legal set (marks expand as sets rotate in) |
| Expanded | All marks | No rotation |
| Unlimited | All cards | No restrictions |

---

## Validation rules

| Rule | Limit |
|---|---|
| Total cards | Exactly 60 |
| Normal cards | Max 4 copies (by `deckLimitID`) |
| Basic Energy | Unlimited |
| ACE SPEC cards | Max 1 across all ACE SPEC cards |
| Radiant cards | Max 1 across all Radiant cards |
| Format legality | Regulation mark must be in allowed set for chosen format |

---

## Key components

| Component | Role |
|---|---|
| `DecksView` + `DecksViewModel` | Deck list, delete |
| `DeckImportView` + `DeckImportViewModel` | Import sheet, parse + resolve pipeline |
| `DeckDetailView` + `DeckDetailViewModel` | Detail, validation, gap, export |

---

## Data dependencies

- `CardRepository` — card lookup for resolution and validation
- `CardOwnershipRepository` — gap analysis
- `DeckRepository` — persist/load decks

---

## Known gaps / TODO

- Decks tab in `CardDetailView` ("Prossimamente") — show which decks contain a card
- Stampe alternative (v2.5) — show other owned printings of the same card in deck detail
- Deck builder manual (v3.3) — add/remove cards without import
