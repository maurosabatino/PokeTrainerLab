# Card Identity Model

Poké TrainerLab distinguishes between physical card variants, functional card identities, deck validation identities and display language.

This distinction is foundational for collection tracking, master set completion and competitive deck building.

## Variant identity

`variantID` identifies a physical card printing or variant.

In Malie this maps to:

```text
ext.tcgl.cardID

It is used for:

master set tracking
foil, reverse, etched and special variants
artwork
card images
ownership by physical variant

Examples:

sv8_32
sv8_32_ph
me3_121
Functional identity

functionalCardID identifies the same functional card across equivalent printings.

In Malie this maps to:

ext.tcgl.archetypeID

It is used for:

grouping equivalent printings
linking localized versions of the same functional card
detecting the same card text and rules across variants

Important: functionalCardID must not be used for max-copy deck validation.

Example:

Charcadet 032 and Charcadet 032 reverse share the same functional identity.
Charcadet 032 and Charcadet 033 may have different functional identities even if they share the same printed name.
Deck limit identity

deckLimitID identifies the copy-limit group used by deck validation.

It must be based on the canonical competitive language, initially:

en-US

It is used for:

max 4 copies rule
deck validation
grouping cards by playable name

Deck validation must not use:

variantID
functionalCardID
localized display names

Example:

Meowth-ex 062, Meowth-ex 107 and Meowth-ex 121 are different variants, may share or differ in functional identity, but belong to the same deck limit group because the playable name is Meowth-ex.

Charcadet 032 and Charcadet 033 are different functional cards, but still belong to the same deck limit group because the playable name is Charcadet.
Display language

The user may choose a preferred display language.

Display language affects:

card name
attack text
ability text
rules text

Display language must not affect deck validation.

The deck builder works on canonical competitive identities. The UI works on localized presentation data.

Summary
variantID
    Physical printed variant.
    Source: Malie cardID.
    Used by: master set, ownership by variant, images, foil.

functionalCardID
    Functional card identity.
    Source: Malie archetypeID.
    Used by: equivalent printings, localized functional matching.

deckLimitID
    Copy-limit group.
    Source: canonical competitive card name, initially en-US.
    Used by: deck validation.

display language
    User-facing localization.
    Used by: UI only.


## Deck import and deck validation

Imported decklists usually identify a specific printed card through:

- card name
- set code
- collector number

Example:

```text
2 Rare Candy SVI 256
1 Meowth ex POR 62
1 Dusknoir SFA 20

This should resolve to a physical card variant, therefore to a variantID.

However, deck validation must aggregate cards by deckLimitID.

Examples:

Rare Candy SVI 256
Rare Candy MEG 175

These are different variants and may have different functional identities, but they share the same deck limit group because the playable card name is Rare Candy.

Dusknoir PRE 37
Dusknoir SFA 20

These may be different functional cards, but they share the same deck limit group because the playable card name is Dusknoir.

Meowth ex POR 62
Meowth ex POR 107
Meowth ex POR 121

These are different collection entries and variants, but they share the same deck limit group because the playable card name is Meowth ex.

Energy cards

Energy cards require special handling.

Basic Energy cards are not limited by the standard max-4-copies rule.

Special Energy cards are limited by deck rules and may also have additional rule marks, for example ACE SPEC.

Therefore, CardType.energy is not enough for deck validation.

The domain model distinguishes:

Basic Energy
Special Energy
Unknown Energy

Deck validation must not treat every Energy card as unlimited.

Examples:

Fire Energy
Psychic Energy
Darkness Energy

These are Basic Energy cards.

Neo Upper Energy
Double Turbo Energy
Jet Energy
Reversal Energy

These are Special Energy cards.

Identity usage summary
variantID
    Used to resolve a deck import line to a specific printed card.

functionalCardID
    Used to group equivalent functional printings.

deckLimitID
    Used to validate max-copy rules.

collectionSlotID
    Used to group variants inside a set collection view.

energyDetails.kind
    Used to distinguish Basic Energy from Special Energy during deck validation.


## Set catalog

The set catalog is loaded from Malie's `index.json`.

The index is used to discover available sets and localized set names.

`CardSet.recordsCount` maps to the `num` field in Malie's index.

Important: `recordsCount` is the number of records contained in the corresponding set JSON. It must not be used as collection progress.

Collection progress is computed only after loading a set and building:

```text
regular total = distinct collectionSlotID
master total = distinct variantID

Owned progress will be computed from persisted ownership data.
