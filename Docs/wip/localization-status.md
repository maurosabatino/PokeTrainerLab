# Localization Status

_Last updated: 2026-06-14_

## Supported languages

| Code | Language |
|------|----------|
| `it` | Italian (source language) |
| `en` | English |
| `de` | German |
| `fr` | French |
| `es` | Spanish |
| `pt` | Portuguese (Brazil) |

All 6 languages are present in `Resources/Localizable.xcstrings`. Italian is the `sourceLanguage`; all other entries are marked `"state": "translated"` or `"state": "stale"` (stale = translated but Xcode flagged them as potentially outdated).

---

## Architecture

### Key system

Keys follow a hierarchical dot-notation, grouped by feature or domain:

```
feature.subsystem.element
```

Examples: `settings.profile.card_language.label`, `card_detail.tab.variants`, `decks.section.energy`.

### L10n namespace enum

`L10n` is a namespace-only empty enum defined in `App/L10n.swift`. Each feature extends it via its own file:

```
App/L10n+Common.swift               — tab labels, error/ok
Features/CardDetail/L10n+CardDetail.swift
Features/Collection/L10n+Collection.swift
Features/Decks/L10n+Decks.swift
Features/Search/L10n+Search.swift
Features/Settings/L10n+Settings.swift
```

Keys are typed as `static let` properties — e.g. `L10n.Settings.Profile.cardLanguageLabel`. Format strings are wrapped in `static func` helpers that call `String(format:)`.

### SwiftLint enforcement

The `no_hardcoded_strings` rule fires on `Text("literal with 3+ chars")` in SwiftUI views. Acceptable alternatives:
- `L10n.*` — primary path
- `Text(verbatim: ...)` — for composed/technical strings (set codes, collector numbers)
- `Text(count, format: .number)` — for plain integers

The rule does **not** fire on `.accessibilityLabel("...")`, `Section("...")`, `Button("...")`, etc. — those require visual auditing.

### DeckSection.displayName

`DeckSection.displayName` is defined as a single non-private extension inside `Features/Decks/L10n+Decks.swift`, backed by `L10n.Decks.Section.*` keys. This replaces the two duplicate `private extension DeckSection` blocks that previously existed in `DeckDetailView.swift` and `DeckImportView.swift` with divergent property names (`displayName` vs `importDisplayName`).

---

## Completed (as of 2026-06-14)

### App / Common
- `L10n.Common.Tab.*` — collection, decks, search, settings
- `L10n.Common.errorTitle`, `L10n.Common.ok`

### Settings (fully localized)
- All 28 keys covering: profile section (card language, competitive format, app language note), language download confirm dialog, language download progress, database section (update, version, already-updated alert), debug section (image cache count + clear dialog, database reset dialog)

### CardDetail
- `L10n.CardDetail.trainerDetailsTitle`
- `L10n.CardDetail.metadataTitle`
- `L10n.CardDetail.sectionPickerLabel` — used in the segmented Picker header (hidden via `.labelsHidden()`)
- `L10n.CardDetail.Tab.info / .variants / .decks` — displayed in the segmented control
- `L10n.CardDetail.addToFavorites / .removeFromFavorites` — accessibility label on the heart button (conditional)
- `L10n.CardDetail.openFullscreen` — accessibility label on the card thumbnail tap area

### Collection
- `L10n.Collection.progressOwned`
- `L10n.Collection.selectionInstruction`
- `L10n.Collection.selectCardsAccessibility` — toolbar "Select" button accessibility label
- `L10n.Collection.viewOptionsAccessibility` — toolbar "View Options" button accessibility label

### Decks
- `L10n.Decks.emptyDescription`
- `L10n.Decks.Detail.copied / .missingCardsHeader / .illegal`
- `L10n.Decks.Import.listSectionTitle`
- `L10n.Decks.Section.pokemon / .trainer / .energy / .unknown` — used in `DeckSection.displayName`

### Search
- `L10n.Search.idleDescription`

### Domain model strings (in xcstrings, consumed via `String(localized:)` inline)
- `card_type_pokemon / _trainer / _energy / _unknown`
- `trainer_subtype_item / _supporter / _stadium / _tool / _technical_machine / _unknown`
- `rule_mark_ace_spec / _pokemon_ex / _mega_pokemon_ex / _radiant / _pokemon_v / _vmax / _vstar / _gx / _ancient / _future / _prism_star`
- `deck.*` — DeckFormat display names

---

## Missing (hardcoded strings remaining)

Counts are approximate (grep on SwiftUI view files; includes Section/Button/LabeledContent etc., not just `Text()`).

| Feature | Approx. hardcoded sites | Notes |
|---------|------------------------|-------|
| `CardDetail` | ~25 | Stats labels (Tipo, Debolezza, Ritirata), section headers (Statistiche, Testo carta), error/loading states ("Carta", "Caricamento…"), "Prossimamente" placeholder, `DetailTab.rawValue` still Italian |
| `Collection` | ~15 | `ExpansionViewOptionsSheet` (Vista, Fine, Reset), `CollectionFilterBar` section titles (Tipo carta, Trainer, Gioco), `ExpansionView` "Annulla" button, `CollectionView` navigation title |
| `Decks` | ~18 | `DecksView` navigation title + "Importa mazzo" button, `DeckImportView` form labels (Nome mazzo, Riepilogo, Carte risolte, Pokémon/Trainer/Energia, Annulla/Salva/Importa), `DeckDetailView` stat labels + Validazione section |
| `Search` | ~6 | Navigation title ("Cerca"), `SearchFilterSheet` (Filtri, Reset, Fine) |
| `Home` | ~8 | Navigation title ("Home") and any body strings |
| `Sets` | ~2 | Navigation title ("Set") only — screen is a placeholder |
| `InitialSync` | 1 | "Riprova" retry button |
| `Settings` | 1 | One formatting string in error message (inline) |

### DetailTab rawValues still Italian

`DetailTab` in `CardDetailView.swift` currently has:
```swift
case info = "Info"
case variants = "Varianti"
case decks = "Mazzi"
```

`displayName` is now backed by L10n, but the rawValues remain Italian strings. These rawValues are internal identifiers (used as `.tag()` values in SwiftUI) and are never displayed directly. However, they could cause confusion. They can be migrated to stable English identifiers (`"info"`, `"variants"`, `"decks"`) in a future pass — this is a cosmetic internal change with no user impact.

---

## Architectural decisions

1. **Source language is Italian, not English.** This is unusual but consistent: string keys are short dot-notation identifiers, not the Italian phrase itself. This avoids the classic "key = translation" ambiguity that occurs when English is the source language and keys look like `"Add to favorites"`.

2. **`String(localized:)` at declaration site.** Keys are resolved at the `static let` level inside `L10n+Feature.swift`. This means values are fully typed and compile-checked, and there is no risk of typo in the key string surfacing at runtime.

3. **Format strings use `String(format:)` wrappers, not `String(localized:)` interpolation.** The `static func` pattern is used instead of `String(localized: "key \(arg)")` because the latter requires Xcode 15+ `.xcstrings` interpolation support, and the current file has mixed `"state": "stale"` entries that suggest some strings were added manually. Consistency with the existing helpers was chosen over the newer interpolation syntax.

4. **One `L10n+Feature.swift` per feature folder.** The file lives inside the feature directory rather than in `App/`, consistent with the "each folder owns its screen" architecture.

5. **Domain model display names via L10n extensions, not Domain code.** `DeckSection.displayName`, `CardType.displayName` (when added), etc., live in `L10n+Feature.swift` extensions, not in `Domain/Models/`. This keeps domain types framework-free while still providing localized display strings where needed in views.

---

## Next steps (priority order)

### 1. CardDetail remaining strings (high value, many screens)
Add to `L10n+CardDetail.swift`:
- Stats labels: `card_detail.stats.type`, `.weakness`, `.retreat`
- Section headers: `card_detail.section.stats`, `card_detail.section.rules`
- Error/loading: `card_detail.error.load_failed`, `card_detail.loading`, `card_detail.fallback_title`
- Placeholder: `card_detail.decks_tab_placeholder`

### 2. DeckImport / DeckDetail (mid-priority, user-facing forms)
Add to `L10n+Decks.swift`:
- `decks.import.form.name_section`, `.nav_title`, `.cancel`, `.save`, `.import_button`
- `decks.import.summary.*` — Riepilogo, Carte risolte, cards not found
- `decks.detail.stats.*` — Carte totali, Pokémon/Trainer/Energia stat rows
- `decks.detail.validation_section`, `.owned_copies`
- `decks.detail.format_picker_label`

### 3. Collection filter bar and options sheet
Add to `L10n+Collection.swift`:
- `collection.filter.card_type_section`, `.trainer_type_section`, `.play_format_section`
- `collection.options.nav_title`, `.done_button`, `.reset_button`
- `collection.expansion.cancel_button`
- `collection.nav_title`

### 4. Search sheet
Add to `L10n+Search.swift`:
- `search.nav_title`, `search.filter.nav_title`, `search.filter.reset`, `search.filter.done`

### 5. Home / Sets / InitialSync
- `home.nav_title`
- `sets.nav_title`
- `initial_sync.retry_button`

### 6. DetailTab rawValues (cosmetic, low priority)
Change `case variants = "Varianti"` → `case variants = "variants"` etc. Update any code that compares `.rawValue` strings directly (none found, but verify before changing).

### 7. Stale strings audit
Run Xcode's "Export Localizations" and check which keys are marked `state: "stale"`. Stale means the Italian source value changed after the translation was submitted. Re-export to translators for those entries.

### 8. Inline error messages in ViewModels
`DeckImportViewModel` and `SettingsView` still have inline Italian error strings passed to `errorMessage`:
```swift
state = .error("Nessuna carta riconosciuta. Controlla il formato del testo e riprova.")
errorMessage = "Impossibile svuotare la cache: \(error.localizedDescription)"
```
These are low-frequency paths but should be L10n keys.
