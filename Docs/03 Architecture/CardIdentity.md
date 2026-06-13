# Card Identity Model

Poké TrainerLab distinguishes four identity concepts. Confusing them causes bugs in collection tracking, deck validation and master set completion.

---

## Identity levels

### variantID — physical variant

Identifies a specific physical card printing, including foil and artwork variant.

**Source:** `ext.tcgl.cardID` from Malie. Falls back to a composite key `{name}_{collectorNumber}_{foilType}_{language}` if absent.

**Used for:**
- Ownership tracking (the user owns 2× `sv8_32_ph`)
- Master set completion (every distinct variantID must be owned)
- Card images (front, foil, etch URLs)
- Foil/reverse/etched variant distinction

**Examples:** `sv8_32`, `sv8_32_ph`, `me3_121`

---

### functionalCardID — functional identity

Identifies the same functional card across equivalent printings (same rules text, same mechanics).

**Source:** `ext.tcgl.archetypeID` from Malie.

**Used for:**
- Grouping equivalent printings in Collection slots
- Linking localized versions of the same functional card

> `functionalCardID` must **not** be used for max-copy deck validation.

**Example:** Charcadet 032 and Charcadet 032 reverse share the same `functionalCardID`.

---

### deckLimitID — deck copy-limit group

Identifies the group used to enforce the max-4-copies rule in deck validation.

**Source:** Canonical competitive card name, initially `en-US`.

**Used for:**
- Max 4 copies rule
- Deck validation
- Grouping cards by playable name

> Deck validation must use `deckLimitID`, **never** `variantID` or `functionalCardID`.
> Display language must not affect deck validation.

**Examples:**
- `Meowth-ex 062`, `Meowth-ex 107`, `Meowth-ex 121` → different variants, same `deckLimitID: "Meowth-ex"`
- `Charcadet 032` and `Charcadet 033` → different functional cards, same `deckLimitID: "Charcadet"`
- `Rare Candy SVI 256` and `Rare Candy MEG 175` → different variants, same `deckLimitID: "Rare Candy"`

---

### collectionSlotIdentity — collection slot key

Groups variants within a set's collection view into a single browsable slot.

**Source:** Composite of `setCode` + `collectorNumber` + `functionalCardID`.

**Used for:**
- Regular set completion (count = distinct `collectionSlotIdentity`)
- Grouping reverse/holo variants of the same card in the grid

---

## Identity usage matrix

| Context | Identity used |
|---|---|
| Ownership tracking | `variantID` |
| Master set completion | `variantID` |
| Card images | `variantID` |
| Collection slot grouping | `collectionSlotIdentity` |
| Regular set completion | `collectionSlotIdentity` |
| Functional card linking | `functionalCardID` |
| Deck max-copy validation | `deckLimitID` |
| UI display name | display language (never affects validation) |

---

## Deck import resolution

Imported decklists identify cards via name + set code + collector number:

```text
2 Rare Candy SVI 256
1 Meowth ex POR 62
1 Dusknoir SFA 20
```

Resolution steps:

1. **Match by setCode + collectorNumber** → resolves to a `variantID`
2. **Record name mismatch** as a warning if the imported name differs from the canonical name (non-blocking)
3. **Validate by `deckLimitID`** → enforces max-copy rules across all variants with the same playable name

---

## Energy cards — special handling

`CardType.energy` alone is insufficient for deck validation.

| Kind | Copy limit |
|---|---|
| Basic Energy (Fire, Water, Psychic, …) | Unlimited |
| Special Energy (Double Turbo, Jet, Neo Upper, …) | Max 4 (default) or 1 if ACE SPEC |

Validation must check `energyDetails.kind`, not just `CardType.energy`.

---

## Collection progress computation

`CardSet.recordsCount` (from Malie index field `num`) is the number of JSON records in the expansion file. **Do not use it as a collection progress target.**

Correct progress is computed after loading the expansion:

```text
regular total  = count of distinct collectionSlotIdentity
master total   = count of distinct variantID

regular owned  = distinct collectionSlotIdentity where any variant is owned ≥ 1
master owned   = distinct variantID where copies ≥ 1
```
