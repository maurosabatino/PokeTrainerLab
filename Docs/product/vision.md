# Product Vision

Poké TrainerLab is a personal and competitive Pokémon TCG workspace for players who need to understand their card pool quickly.

The app helps a player answer practical questions:

- Which cards do I own?
- Which cards am I missing for a deck?
- Which sets contain cards relevant to my play?
- What should I bring, buy, trade for, or prioritize before an event?
- Which cards matter for league, prerelease, deck testing, and deck building?

The product is focused on competitive usefulness, not pure collecting or financial portfolio tracking. Market price can become useful later, but it should support decisions about playable cards rather than dominate the product.

## Core Jobs

- Manage the user's owned Pokémon TCG card pool.
- Browse sets and cards with enough detail for gameplay decisions.
- Search cards by useful competitive criteria.
- Compare deck requirements against owned cards.
- Identify missing cards and possible acquisition priorities.
- Support fast decisions during league nights, prerelease events, purchases, and trades.

## Product Principles

- Competitive context comes first.
- Ownership state must be clear and fast to update.
- Card identity must distinguish print, playable card, deck limit identity, and localized display.
- The app should work well with local data before requiring a backend.
- Deck-building workflows should be useful with mock data first, then improve as real datasets and persistence mature.
- Agent-facing documentation should make the codebase easier to modify without forcing broad rewrites.

## Non-Goals For Now

- Full market portfolio management.
- Social trading network.
- Real-time multiplayer deck collaboration.
- Heavy backend dependency for core browsing and ownership workflows.
