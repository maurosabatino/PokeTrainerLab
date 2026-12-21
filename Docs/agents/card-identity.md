# Card Identity Model

Read this when working on: deck validation, ownership, card lookup, DTO mapping.

Defined in `PokeTrainerLabDomain/Sources/PokeTrainerLabDomain/Models/Cards/CardIdentity.swift`.

```swift
public struct CardIdentity: Sendable, Hashable, Codable {
    public let variantID: String         // physical printing — ownership, image URLs, DB PK
    public let functionalCardID: String  // legacy catalog identity; not proof of gameplay equivalence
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

## Browsing printings and checking deck substitutes

`CardReprintEquivalence` uses the TCG Live `ext.tcgl.archetypeID` published
by Malie. TCGdex remains the primary catalog. The resource
`malie-reprints-v1.json` contains only metadata: TCGdex base IDs, the
guarded canonical deck-limit name and the provider family ID. Refresh it
with `python3 scripts/generate-malie-reprint-index.py`. The generator joins
unambiguous set and collector numbers, checks English names/category and
rejects ambiguous provider IDs. Review the diff before shipping updates.
No artwork is bundled and no runtime Malie request is needed.

Migration v7 fills the existing `archetype_id` column for covered
international TCGdex rows, without changing primary keys, variant IDs,
deck-limit IDs, collection slots, quantities, deck rows or pricing.
The same lookup runs when mapping future TCGdex syncs. A newer snapshot
would need a subsequent migration to enrich rows already saved.

Two known, different provider IDs never merge. If a family ID is
unavailable, fall back to complete normalized mechanics, not the name
alone. Unknown legacy gameplay data is not assumed to be empty. Browsing
does not certify legality: the deck still needs a directly legal
printing, and format bans win. Basic Energy retains its separate lookup.
Japanese and other non-covered cards use only the mechanics fallback.

## Legacy 30th Celebration aliases

Older TCGdex imports could store both `__holo` and
`__normal+stamp-30th-anniversary` beside one stamped printing.
`AnniversaryCatalogAliases` hides only exact aliases of a current
stamped primary with the same set, language, number, deck identity and
artwork. It consolidates ownership by language in one transaction at
database open and after a relevant catalog upsert. Historical card IDs
remain addressable by exact ID so saved decks, prices, and collection
references are not discarded. No schema change or reset is needed.


## Fullscreen card-back reference

`CardBackInternational` is the international back from page 4 of the
[official Pokémon TCG Alternative Play Handbook](https://assets.pokemon.com/assets/cms2/pdf/trading-card-game/tcg-alternative-play-handbook-en.pdf#page=4).
It is a local visual reference, not a way to infer an unverified physical
printing. The viewer only offers it for the known international Scarlet &
Violet, Mega Evolution and 30C catalog families; other markets and releases
keep their front. Foil relief is independently tied to the exact source mask.
