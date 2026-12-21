# Card Identity Model

Read this when working on: deck validation, ownership, card lookup, DTO mapping.

Defined in `PokeTrainerLabDomain/Sources/PokeTrainerLabDomain/Models/Cards/CardIdentity.swift`.

```swift
public struct CardIdentity: Sendable, Hashable, Codable {
    public let variantID: String         // physical printing — ownership, image URLs, DB PK
    public let functionalCardID: String  // groups equivalent printings across sets
    public let deckLimitID: String       // deck copy-limit validation — derived from canonical EN name
    public let localizedNameKey: String  // stable key for grouping by localised name
    public let archetypeID: String?      // upstream archetype id (when provided by data source)
}
```

**Rules:**
- Ownership (`card_ownership` table) is keyed on `variant_id`.
- Deck validation **must use `deckLimitID`**, never `variantID` or `functionalCardID`. See §5.1 of CODE_AUDIT for the historical bug.
- Images are fetched by URLs stored in `image_front` / `image_foil` / `image_etch` — never re-derive from `variantID`.

## Energy card special handling

`CardType.energy` alone is insufficient for deck validation. Always check `energyDetails.kind`:

```swift
if card.cardType == .energy, card.energyDetails?.kind == .basic {
    // Basic Energy — unlimited copies allowed in a deck
}
// Wrong: treats special energy as unlimited
if card.cardType == .energy { ... }
```

`EnergyCardKind` (in `Models/Cards/EnergyDetails.swift`) cases: `.basic` (unlimited), `.special` (copy-limited, usually 4), `.unknown`.

## Browsing printings in card detail

`FindCatalogPrintingsUseCase` expands Trainer and Energy printings across
sets in the current catalog language. Historical character subtitles on
some Trainer cards and the “Basic” prefix on basic Energy are catalog
aliases for browsing, not new ownership keys or evidence of format legality.
Pokémon keep the existing within-set grouping; switching prints still
selects a distinct `variantID` for ownership, prices and artwork.

## Legacy 30th Celebration aliases

Older TCGdex imports could store both `__holo` and
`__normal+stamp-30th-anniversary` beside one stamped printing.
`AnniversaryCatalogAliases` hides only exact aliases of a current
stamped primary with the same set, language, number, deck identity and
artwork. It consolidates ownership by language in one transaction at
database open and after a relevant catalog upsert. Historical card IDs
remain addressable by exact ID so saved decks, prices, and collection
references are not discarded. No schema change or reset is needed.
