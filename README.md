## Card identity model

Poké TrainerLab distinguishes three identity levels:

- `variantID`: identifies a physical/printed variant. In Malie this maps to `ext.tcgl.cardID`.
- `functionalCardID`: identifies the same functional card text/rules. In Malie this maps to `ext.tcgl.archetypeID`.
- `deckLimitID`: identifies the card-name group used for deck copy limits. Based on canonical `en-US` name.

Deck validation must use `deckLimitID`. See [Card Identity Model](Docs/03%20Architecture/CardIdentity.md).

## Documentation

Full documentation lives in [`Docs/`](Docs/README.md):

- [Atlante delle schermate](Docs/SCREEN_ATLAS.md) — inventario dei flussi e screenshot reali chiari/scuri
- [Roadmap prodotto](Docs/01%20Product/Product%20Operating%20Model.md#roadmap) — stato delle tappe, verifiche e lavori ancora aperti
- [Mac nativo: vertical slice](Docs/architecture/macos-native-workspace.md) — target, catalogo condiviso, storage e prossimi passi
- [Architecture Overview](Docs/03%20Architecture/Overview.md) — layers, modules, dependency flow
- [Data Flow](Docs/03%20Architecture/DataFlow.md) — loading strategy, caching, threading
- [Card Identity](Docs/03%20Architecture/CardIdentity.md) — variantID / functionalCardID / deckLimitID
- [Design System](Docs/03%20Architecture/DesignSystem.md) — PTL tokens and components
- [Japanese expansion branding](Docs/architecture/japanese-set-branding.md) — reproducible logo and packaging recovery
- [Shared indexed catalog](Docs/architecture/catalog-archive.md) — per-set data, integrity and reproducible generation
- [Local Dex catalog audit](Docs/architecture/dex-catalog-audit.md) — optional read-only quality comparison and public-source corroboration
- [Local TCG Live audit](Docs/architecture/tcgl-local-audit.md) — optional read-only catalog and texture inspection
- [Japanese printing finishes](Docs/architecture/japanese-finish-corrections.md) — reproducible finish corrections preserving collection identity
