
## Card identity model

Poké TrainerLab distinguishes three identity levels:

- `variantID`: identifies a physical/printed variant. In Malie this maps to `ext.tcgl.cardID`.
- `functionalCardID`: identifies the same functional card text/rules. In Malie this maps to `ext.tcgl.archetypeID`.
- `deckLimitID`: identifies the card-name group used for deck copy limits. It must be based on the canonical competitive language, initially `en-US`.

Deck validation must use `deckLimitID` for max-copy rules, not `variantID` and not `functionalCardID`.

## Architecture notes

- [Card Identity Model](Docs/Architecture/CardIdentity.md)

- [Task 1 Exit Criteria](Docs/Architecture/Task1ExitCriteria.md)
