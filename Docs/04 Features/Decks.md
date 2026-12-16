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

### Browse tournaments and compare the metagame

Open **Tornei** from **Mazzi** to see published Standard events from Limitless Play. Select an event for the top eight or full standings. A published list opens a prefilled import preview. Saving preserves cards unresolved against the local catalog. The paper tournament database and RK9 open in the browser.

Open **Meta Standard** from **Home** or **Tornei**, or **Confronto con il meta** from a deck’s match history. The app samples up to 12 of the largest events with published placings among the 100 most recent within 30 days. It checks at most 18 standings to complete the sample. It shows the date range and how many standings were available. Usage and matchup shares include players without an identified archetype. Win rate comes from the published match records, with a tie worth half a win. Comparison uses the archetype names displayed by Limitless and highlights the share with no assessment.

### Record matches and assess matchups

Open **Partite e matchup** from a deck and tap **Registra partita**. Enter the opposing archetype, outcome, format and date, plus an optional event and notes. Tap a history row to edit it or swipe left to delete. The statistics show wins, losses and ties for the deck, each opposing archetype and each event. Each tie counts as half a win for the displayed percentage.

Add an assessment in **Matrice matchup**. Saving another assessment for the same opposing archetype replaces the previous one. Capitalization and surrounding spaces do not affect grouping. Matches and assessments are stored in the local competition archive.

In Standard, **Rischio rotazione** flags printings with the oldest currently legal regulation mark when the local catalog has no equivalent printing with a newer legal mark. The badge is a forecast and leaves current legality unchanged. [Play! Pokémon rules and formats](https://play.pokemon.com/en-us/resources/rules/)

### Edit deck notes

Open **Note del mazzo** from a deck to edit its optional title and playbook. Save with both fields blank to remove the note. Notes are local and travel with decks in the JSON backup.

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
