# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Commands

```bash
# First-time setup (installs xcodegen, swiftlint, swiftformat via Homebrew)
make setup

# Regenerate Xcode project after editing project.yml
make generate

# Lint (also runs as a pre-build script in Xcode)
make lint

# Format all source directories
make format

# Open in Xcode
make open

# Clean derived data and Xcode project
make clean
```

Tests run from Xcode (Cmd+U) or via `xcodebuild test -scheme PokeTrainerLab`. The project uses `xcodegen` — always regenerate after editing `project.yml`.

## Architecture

The app is structured as a single Xcode target with source split across top-level directories:

```
App/        — Entry point, AppDependencyContainer, AppEnvironment, RootView
Domain/     — Protocols, models, use cases (no framework dependencies)
Data/       — Concrete implementations of Domain protocols
Features/   — SwiftUI screens (Home, Collection, Decks, Search, Sets, CardDetail)
DesignSystem/ — Reusable UI components, tokens, modifiers
Tests/      — Unit tests mirroring Domain/ and Data/ structure
```

### Dependency flow

`App` → `Features` → `Domain` ← `Data`

`AppDependencyContainer` wires everything at startup. Features receive dependencies through their `init` (constructor injection), not via environment objects or singletons. ViewModels are `@MainActor final class` conforming to `ObservableObject`.

### Environments

`AppEnvironment` controls the data stack:
- `.bundled` — uses `MockCardRepository` / `MockCardSetRepository` (default, offline)
- `.remoteCached` — uses Malie remote API with `FileMalieCacheStore`

### Data layer

**Malie** is the remote card data source. DTOs (`MalieCardDTO`, etc.) live in `Data/Malie/` and are mapped to Domain models via `Data/Mappers/`. Remote calls go through `MalieHTTPClient` → `MalieRemoteExpansionLoader` → repository.

**Persistence:**
- `FileCardOwnershipRepository` — ownership data on disk; falls back to `InMemoryCardOwnershipRepository`
- `FileExpansionMetadataCacheStore` — caches computed expansion metadata
- `UserDefaultsExpansionViewPreferencesStore` — view preferences

### Loading strategy

All heavy data loading must be background-first. The UI must be usable as soon as the set index loads. Expansion JSONs download in the background progressively. If remote/preload fails, the app continues with cached or partial data.

## Card identity model

Three distinct identity levels — confusing them causes bugs:

| Field | Source | Used for |
|---|---|---|
| `variantID` | Malie `ext.tcgl.cardID` | Physical variant, images, foil, ownership |
| `functionalCardID` | Malie `ext.tcgl.archetypeID` | Grouping equivalent printings |
| `deckLimitID` | Canonical `en-US` card name | Max-copy deck validation |

**Deck validation must use `deckLimitID`**, never `variantID` or `functionalCardID`.

Energy cards require special handling: `CardType.energy` alone is not enough — use `energyDetails.kind` to distinguish Basic Energy (unlimited copies) from Special Energy (copy-limited).

## Code style

- SwiftFormat and SwiftLint are enforced. Max line length: 140 (warning) / 180 (error).
- `force_cast` and `force_try` are errors. `force_unwrapping` is a warning.
- 4-space indentation, no semicolons, `self` removed where not needed.
- Imports sorted; test-only `@testable` imports placed at the bottom.

## Testing

Tests live in `Tests/PokeTrainerLabTests/` mirroring `Domain/` and `Data/` structure. Coverage targets apply to `Domain/Models`, `Domain/UseCases`, `Data/Mappers`, and critical `Data/Malie` paths (aim for ~80%+; close to 100% for critical use cases). SwiftUI coverage is not a priority.

`TestPokemonCardFactory` in `Tests/` is the shared factory for building test cards.
