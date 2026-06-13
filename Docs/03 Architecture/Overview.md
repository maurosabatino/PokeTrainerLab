# Architecture — Poké TrainerLab

## Overview

Single-target iOS app (iOS 17.0+, Swift 5.10) structured in five top-level directories following Clean Architecture principles.

```
App/          — Entry point, DI container, root navigation
Domain/       — Pure business logic: protocols, models, use cases
Data/         — Concrete implementations of Domain protocols
Features/     — SwiftUI screens, one folder per tab/flow
DesignSystem/ — Reusable UI components and design tokens (PTL prefix)
Tests/        — Unit tests mirroring Domain/ and Data/
```

Dependency rule: `App → Features → Domain ← Data`. The Domain layer has zero framework imports. Features and Data depend on Domain interfaces, never on each other.

---

## App Layer

| File | Role |
|---|---|
| `PokeTrainerLabApp.swift` | `@main` entry point; creates `AppDependencyContainer(.remoteCached)` |
| `AppEnvironment.swift` | Enum: `.bundled` (offline mocks) / `.remoteCached` (Malie API + file cache) |
| `AppDependencyContainer.swift` | Wires all dependencies at startup; factory methods for shared use cases |
| `RootView.swift` | `TabView` with Collection / Decks / Search tabs |

### AppDependencyContainer initialization chain

```
AppEnvironment.remoteCached
  └── MalieHTTPClient (URLSession)
  └── FileMalieCacheStore        (try? → silent fallback, no in-memory fallback)
  └── MalieRemoteSetIndexLoader  (remote + cache)
  └── MalieRemoteCardRepository  (actor; in-memory card cache per set)
  └── FileCardOwnershipRepository (try? → InMemoryCardOwnershipRepository)
  └── FileDeckRepository          (try? → InMemoryDeckRepository)
  └── FileExpansionMetadataCacheStore (try? → no fallback exposed)
  └── UserDefaultsExpansionViewPreferencesStore
```

`try?` operators are intentional: if a file store fails to initialize (permissions, corrupt storage), the app continues with in-memory alternatives. The tradeoff is that initialization failures are invisible unless explicitly logged.

---

## Domain Layer

### Models

#### Card identity (three distinct levels — confusing them causes bugs)

| Field | Source | Used for |
|---|---|---|
| `variantID` | Malie `ext.tcgl.cardID` | Physical variant, images, foil, ownership tracking |
| `functionalCardID` | Malie `ext.tcgl.archetypeID` | Grouping equivalent printings in Collection slots |
| `deckLimitID` | Canonical `en-US` card name | Max-copy deck validation |

See [CardIdentity.md](CardIdentity.md) for full details.

#### Core card model

`PokemonCard` is the central value type. It carries:
- `CardIdentity` — the three IDs above
- `CardType` — `.pokemon` / `.trainer` / `.energy` / `.unknown`
- `CardRuleIdentity` — set of `CardRuleMark` (ex, VMAX, ACE SPEC, Radiant, …)
- `CardRuleBlocks` — ordered list of attacks, abilities, text boxes
- `CardImages` — optional front/foil/etch URLs
- `CardOwnership` (optional, injected by repository)

Type-specific details live in separate structs attached to `PokemonCard`:
- `PokemonDetails` — stage, HP, types, weakness, retreat cost
- `TrainerDetails` — subtype (item/supporter/stadium/tool/TM)
- `EnergyDetails` — kind (basic/special/unknown) + energy type

#### Collection models

```
CardCollectionSlot          — one slot = one card identity, N variants
  └── CollectionSlotIdentity  — setCode + collectorNumber + functionalCardID
  └── [PokemonCard]           — sorted variants (regular first, then foils)

CardCollectionSlotOwnershipSummary — slot-level owned count
CollectionOwnershipSummary         — set-level totals
ExpansionOwnershipSummary          — regular/master completion ratios
CollectionSetSummary               — CardSet + metadata + ownership
```

#### Deck models

```
Deck
  └── [DeckCard]              — variantID, functionalCardID, deckLimitID, section, quantity
  └── [DeckImportLine]        — unresolved lines from import (stored for diagnostics)

DeckFormat                   — .standard / .expanded / .unlimited
DeckValidationIssue          — invalidTotalCards / tooManyCopies / tooManyAceSpec / tooManyRadiant / unresolvedVariant / illegalInFormat
DeckCopyLimit                — .unlimited (basic energy) / .maximum(Int)
CardGap / DeckGapAnalysis    — per-card and aggregate ownership gap
```

#### Search & filtering

```
CardFilter          — query string + type/tag/energyType/damage/retreat filters
CardSearchIndex     — pre-computed searchable fields per card; matches(_ query) method
CompetitiveTag      — 33 enum cases (hasAbility, highDamage, aceSpec, drawEngine, …)
CardCategory        — .pokemon(stage?) / .trainer(subtype?) / .energy / .unknown
```

### Repositories (protocols)

| Protocol | Async pattern | Implementations |
|---|---|---|
| `CardRepository` | `async throws` | `MockCardRepository`, `MalieRemoteCardRepository` |
| `CardSetRepository` | `async throws` | `MockCardSetRepository`, `MalieRemoteSetIndexLoader` |
| `CardOwnershipRepository` | `async throws` | `InMemoryCardOwnershipRepository`, `FileCardOwnershipRepository` |
| `DeckRepository` | `async throws` | `InMemoryDeckRepository`, `FileDeckRepository` |
| `ExpansionMetadataCacheStore` | `throws` (sync) | `FileExpansionMetadataCacheStore` |
| `ExpansionViewPreferencesStore` | `throws` (sync) | `UserDefaultsExpansionViewPreferencesStore` |

> `ExpansionMetadataCacheStore` and `ExpansionViewPreferencesStore` are synchronous while all other protocols are async. This is a known inconsistency — they are called from async contexts via `Task` wrappers and are safe in practice, but diverge from the established pattern.

### Use Cases

#### Collection
| Use Case | Input | Output |
|---|---|---|
| `BuildCollectionSlotsUseCase` | `[PokemonCard]` | `[CardCollectionSlot]` sorted by collector number |
| `BuildCollectionOwnershipSummaryUseCase` | `[CardCollectionSlot]`, `[CardOwnership]` | `CollectionOwnershipSummary` |
| `BuildCardCollectionSlotOwnershipSummaryUseCase` | slot + ownerships | `CardCollectionSlotOwnershipSummary` |
| `BuildExpansionOwnershipSummaryUseCase` | metadata + ownerships | `ExpansionOwnershipSummary` |
| `AddCardsToCollectionUseCase` | variantIDs + repository | saves ownership records |
| `UpdateCardOwnershipUseCase` | variantID + delta + repository | increment/decrement ownership |

#### Search
| Use Case | Notes |
|---|---|
| `BuildCardSearchIndexUseCase` | Large (410 lines); builds `[CardSearchIndex]` from `[PokemonCard]`; assigns `CompetitiveTag`s using keyword matching on card text and metadata |
| `FilterCardsUseCase` | Applies `CardFilter` against `[CardSearchIndex]`; supports multi-criteria AND logic |

#### Deck
| Use Case | Notes |
|---|---|
| `ParseDeckImportUseCase` | Regex-free line parser; handles PTCGL and Italian formats; recognizes Italian section headers (pokémon/allenatore/energia) |
| `ResolveDeckImportLinesUseCase` | Matches import lines to cards by setCode + collectorNumber; records name mismatches as warnings |
| `BuildDeckFromResolvedImportUseCase` | Creates `Deck` from resolved lines |
| `ValidateDeckUseCase` | Validates 60-card count, copy limits (4x default), ACE SPEC (1x), Radiant (1x), Standard format legality (Regulation Marks E–I) |
| `ResolveDeckCopyLimitUseCase` | Returns `.unlimited` for basic energy, `.maximum(4)` otherwise |
| `AnalyzeDeckGapUseCase` | Computes per-card missing copies against `CardOwnershipRepository` |
| `ExportDeckUseCase` | Serializes `Deck` to PTCGL text format (Italian section labels) |

#### Expansion metadata
| Use Case | Notes |
|---|---|
| `BuildExpansionMetadataUseCase` | Counts regularSlotsCount (unique `CollectionSlotIdentity`) and masterVariantsCount (unique `variantID`) |
| `ResolveExpansionMetadataUseCase` | Cache-first: validates hash before using cached metadata; recomputes if stale |
| `PreloadExpansionMetadataUseCase` | Parallel loading with `maxConcurrentLoads = 4`; reports per-set failures in `ExpansionMetadataPreloadResult` |

---

## Data Layer

### Malie data source

Malie is the remote card database. Base URL: `https://cdn.malie.io/file/malie-io/tcgl/export/`

**Loading chain:**
```
MalieEndpointBuilder       — builds CDN URLs from set resourcePath
MalieHTTPClient            — protocol; URLSessionMalieHTTPClient for production
FileMalieCacheStore        — actor; caches raw Data keyed by MalieCacheKey
MalieRemoteSetIndexLoader  — loads set index JSON; cache-first, fallback on error
MalieRemoteExpansionLoader — loads expansion JSON; cache-first, fallback on error
MalieRemoteCardRepository  — actor; in-memory card cache per set (loadedCardsByID dict)
```

**DTOs → Domain mappers:**
```
MalieSetIndexEntryDTO  →[MalieSetMapper]→    CardSet
MalieCardDTO           →[MalieCardMapper]→   PokemonCard
```

`MalieCardMapper` is the most complex component (280 lines). Key mapping decisions:
- `variantID` = `ext.tcgl.cardID` if present, else `fallbackID()` (name + collectorNumber + foil + language joined with `_`)
- `functionalCardID` = `ext.tcgl.archetypeID` if present, else `fallback_functional_*`
- Energy kind detection: multi-step check on tags, subtype, name, rarity — handles both Italian and English keyword variants
- Rule mark extraction: normalizes tag names and matches against known mark strings

`MalieSetMapper` extracts set code from the resource path filename (`{code}.{language}.json`) and sanitizes HTML entities in set names.

### Persistence

| Implementation | Actor | Storage | Versioned |
|---|---|---|---|
| `FileDeckRepository` | yes | `Caches/decks_v1.json` via `DeckStorageEnvelope` | yes (v1) |
| `FileCardOwnershipRepository` | yes | `Caches/ownership_v1.json` via `CardOwnershipStorageEnvelope` | yes (v1) |
| `FileExpansionMetadataCacheStore` | no | `Caches/expansion_metadata/{setID}.json` | hash-validated |
| `FileMalieCacheStore` | yes | `Caches/malie/{sanitizedKey}` | none (raw Data) |
| `UserDefaultsExpansionViewPreferencesStore` | no | `UserDefaults` key `expansion_view_preferences` | none |

Atomic writes: File repositories write to a `.tmp` file then `replaceItem` to avoid partial writes.

Zero-copy cleanup: `FileCardOwnershipRepository` filters out entries with `copies == 0` before saving.

---

## Features Layer

### Tab structure

```
TabBar
├── Collection  — set list → expansion grid → card detail
├── Decks       — deck list → deck detail (+ import sheet)
└── Search      — global cross-expansion search with filters
```

`SetsView` exists as a file but is unimplemented (placeholder). The Collection tab already covers set browsing.

### ViewModel pattern

All ViewModels are `@MainActor final class` conforming to `ObservableObject`. Dependencies are injected via `init`. ViewModels never hold references to other ViewModels.

```
View (@StateObject ViewModel)
  └── ViewModel
        └── UseCase(s) called via async Task
        └── Repository (injected, async)
```

### Collection flow

```
CollectionView (CollectionViewModel)
  ├── Loads CardSet list on appear
  ├── Starts PreloadExpansionMetadataUseCase in background
  └── CollectionSetCardView (per set, shows completion %)
        └── ExpansionView (ExpansionViewModel)
              ├── Loads cards for set on appear
              ├── Applies CollectionDisplayMode (regular/master variants)
              ├── Applies ExpansionSortMode (collectorNumber/name/cardType)
              └── CollectionSlotThumbnailView (per slot)
                    └── CardDetailView (on tap)
```

### Deck flow

```
DecksView (DecksViewModel)
  ├── DeckImportView (DeckImportViewModel) — sheet
  │     └── ParseDeckImportUseCase → ResolveDeckImportLinesUseCase → BuildDeckFromResolvedImportUseCase
  └── DeckDetailView (DeckDetailViewModel) — navigation push
        ├── ValidateDeckUseCase
        ├── AnalyzeDeckGapUseCase
        └── ExportDeckUseCase
```

### CardDetail

Three-tab view (Info / Variants / Decks):
- **Info**: hero image with foil effect (CMMotionManager tilt + MeshGradient on iOS 18), card rules, trainer/pokemon/energy details, ownership counter
- **Variants**: all printings with same `deckLimitID`; ownership per variant
- **Decks**: placeholder ("Prossimamente")

Foil rendering: `CardDetailView` uses `CMMotionManager` for device tilt and `MeshGradient` (iOS 18+) for shimmer effect on foil cards. The manager is started/stopped in `.onAppear`/`.onDisappear`.

---

## Design System

All components use the `PTL` prefix. Tokens are in `DesignSystem/Tokens/`:

| Token file | Constants |
|---|---|
| `PTLSpacing.swift` | xxs(4) xs(8) sm(12) md(16) lg(24) xl(32) xxl(48) |
| `PTLCornerRadius.swift` | sm(8) md(12) lg(16) xl(24) pill(999) |
| `PTLColors.swift` | binderBlue, cyan, amber; semantic: primaryText, accent, success, warning |
| `PTLShadow.swift` | `.card`, `.subtle` |

Key components:

| Component | Purpose |
|---|---|
| `PTLSettingsSectionCard` | Generic section container with icon tile; used in CardDetail, ExpansionViewOptions |
| `PTLExpansionHeaderCard` | Set header with gradient background |
| `PTLChip` | Filter chip (selected/unselected states) |
| `PTLBadge` | Small capsule label |
| `PTLOwnershipBadge` | Green badge with copy count |
| `PTLVariantBadge` | Cyan badge with variant count |
| `PTLCardSkeletonGrid` | Loading placeholder grid |

---

## Testing

Tests live in `Tests/PokeTrainerLabTests/` mirroring `Domain/` and `Data/` structure.

**Test utilities:**
- `TestPokemonCardFactory` — parametric factory for `PokemonCard` test fixtures
- `InMemoryMalieCacheStore` — in-memory `MalieCacheStore` for Malie loader tests
- `MockMalieHTTPClient` — configurable HTTP stub
- `MockCardRepository` / `MockCardSetRepository` — in-memory implementations used in tests and `.bundled` environment

**Coverage targets:** Domain/Models, Domain/UseCases, Data/Mappers, Data/Malie paths ~80%+; critical use cases close to 100%. SwiftUI not targeted.

**Test patterns:**
- Use case tests inject in-memory repositories and assert on output
- File repository tests write to a temp directory and verify round-trip correctness
- Mapper tests decode fixture JSON and assert on mapped fields

---

## Known gaps and deferred decisions

| Item | Status |
|---|---|
| `SetsView` | Placeholder file; tab not in navigation — to be removed or repurposed |
| CardDetail → Decks tab | "Prossimamente" placeholder |
| `isFavorite` in CardDetailHeroView | `@State` only, not persisted |
| `updatedAt` in storage envelopes | Initialized at container creation, not updated on each save |
| `MalieRemoteCardRepository` cache | Unbounded in-memory dict; cleared only on app restart |
| `BuildCardSearchIndexUseCase` | 410 lines; keyword arrays for tag detection are hardcoded |
