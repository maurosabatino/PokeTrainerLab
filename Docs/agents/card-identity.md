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
