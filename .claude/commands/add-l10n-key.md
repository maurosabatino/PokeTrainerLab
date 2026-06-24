---
name: add-l10n-key
description: Add a new L10n key — both the Swift `static let` in the right L10n+<Namespace>.swift file AND the entry in Resources/Localizable.xcstrings across all 6 languages. Use when the user asks "aggiungi chiave L10n", "nuova stringa <namespace>.<key>", "add localization key", or similar. Inputs: namespace, swiftKeyName, Italian text, optional translations for other languages.
---

# add-l10n-key

Add one localised string in the canonical PokeTrainerLab way.

## Inputs

Parse from the user's prompt:

- **`<Namespace>`** — required. PascalCase, matches an existing L10n enum (e.g. `Home`, `CardDetail`, `Common`). If unknown, ASK first.
- **`<keyName>`** — required. camelCase Swift identifier (e.g. `welcomeTitle`, `emptySubtitle`).
- **`<italianText>`** — required. The source-of-truth string (it-IT). If absent, ASK.
- **`<otherTranslations>?`** — optional. Map of `{ en: "...", de: "...", es: "...", fr: "...", pt: "..." }`. Missing entries fall back to the Italian text marked as `"new"`.

## Derived values

- `<key_snake>` = snake_case of `<keyName>` (e.g. `welcomeTitle` → `welcome_title`)
- `<ns_snake>` = snake_case of `<Namespace>` (e.g. `CardDetail` → `card_detail`)
- **xcstrings key** = `<ns_snake>.<key_snake>` (e.g. `card_detail.welcome_title`)
- **L10n+<Namespace>.swift** path:
  - `Common` → `App/L10n+Common.swift`
  - any other → `Features/<Namespace>/L10n+<Namespace>.swift`

## Validation (before writing anything)

1. The L10n+<Namespace>.swift file exists. If not, suggest `/add-feature <Namespace>` (for new feature) or ask which file should host the key.
2. The xcstrings key does NOT already exist. Check with:
   ```bash
   jq -e --arg k "<ns_snake>.<key_snake>" '.strings | has($k)' Resources/Localizable.xcstrings
   ```
   If true: STOP, tell the user the key already exists, show the current Italian translation, ask if they want to update it (would need different flow).

## Steps

### 1. Insert the Swift `static let`

Use the `Edit` tool. The file follows this pattern:

```swift
extension L10n {
    enum <Namespace> {
        static let existingKey = String(localized: "<ns_snake>.existing_key")
        // <-- INSERT NEW LINE HERE (alphabetical or grouped — match the surrounding style)
    }
}
```

Insert:
```swift
static let <keyName> = String(localized: "<ns_snake>.<key_snake>")
```

Match the indentation of surrounding `static let` lines (4 spaces inside the enum).

### 2. Insert the xcstrings entry

Build the localizations object. Italian gets `state: "translated"`; for other languages, use the provided translation with `state: "translated"`, or fall back to the Italian text with `state: "new"`.

```bash
# pseudocode — substitute real values
jq --arg k "<ns_snake>.<key_snake>" \
   --arg it "<italianText>" \
   --arg en "<en or italianText>" --arg en_state "translated or new" \
   --arg de "<de or italianText>" --arg de_state "translated or new" \
   --arg es "<es or italianText>" --arg es_state "translated or new" \
   --arg fr "<fr or italianText>" --arg fr_state "translated or new" \
   --arg pt "<pt or italianText>" --arg pt_state "translated or new" \
'.strings[$k] = {
  "localizations": {
    "it": { "stringUnit": { "state": "translated", "value": $it } },
    "en": { "stringUnit": { "state": $en_state,    "value": $en } },
    "de": { "stringUnit": { "state": $de_state,    "value": $de } },
    "es": { "stringUnit": { "state": $es_state,    "value": $es } },
    "fr": { "stringUnit": { "state": $fr_state,    "value": $fr } },
    "pt": { "stringUnit": { "state": $pt_state,    "value": $pt } }
  }
}' Resources/Localizable.xcstrings > Resources/Localizable.xcstrings.tmp \
  && mv Resources/Localizable.xcstrings.tmp Resources/Localizable.xcstrings
```

### 3. Verify

```bash
jq -e --arg k "<ns_snake>.<key_snake>" '.strings[$k].localizations.it.stringUnit.value' Resources/Localizable.xcstrings
```

If this prints the expected Italian text, success.

### 4. Summary to user

End with one line:

```
L10n.<Namespace>.<keyName> ready. Italian source: "<italianText>". 5 langs <translated/marked "new" → translate before merging>.
```

## Rules

- xcstrings keys are dot-separated snake_case. Source language is Italian (`it`). Other languages: `en`, `de`, `es`, `fr`, `pt`.
- `state: "new"` flags Xcode's Strings Catalog editor to surface the entry as untranslated.
- Never edit `Localizable.xcstrings` with `sed` — always go through `jq` so the JSON stays well-formed.
- **Heads-up on diff size:** `jq` re-serializes the file with `"key":` (no space) and inlines empty `{}` objects, whereas Xcode writes `"key" :` (space before colon) and expands empty objects across lines. The semantic diff is just the one new key, but git will show every line changed. Either open `Localizable.xcstrings` in Xcode once after the script (Xcode rewrites it in its native format) or commit the noisy diff as a one-off. Tell the user which you did.
- The Swift extension MUST exist before inserting the `static let`. If it doesn't, route the user to `/add-feature`.
- If the L10n key SwiftLint rule `no_hardcoded_strings` fires after this, that's a separate bug — the rule only fires on `Text("literal")`, not on `String(localized:)`.
