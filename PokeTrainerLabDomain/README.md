# PokeTrainerLabDomain

Pure-Swift domain layer for a competitive Pokémon TCG iOS app. Owns the
business logic the rest of the app reasons about — cards, decks, collection,
matches, statistics — and the repository contracts the data layer must satisfy.

**Zero third-party dependencies. No persistence, no networking, no UI.**

## Role in the architecture

```
┌──────────────────────────────────────────────────────────┐
│                       App target                         │
│  (SwiftUI views, view models, AppDependencyContainer,    │
│   image cache, logging, user-preferences storage)        │
└──────────────────────────────────────────────────────────┘
              │ depends on                  │ depends on
              ▼                              ▼
┌──────────────────────────┐   ┌──────────────────────────┐
│   PokeTrainerLabDomain   │◀──│   PokeTrainerLabData     │
│                          │   │                          │
│  • Domain models         │   │  • TCGDex + Malie        │
│  • Repository protocols  │   │    data sources          │
│  • Use cases             │   │  • GRDB persistence      │
│  • Typed errors          │   │  • Sync orchestrator     │
└──────────────────────────┘   └──────────────────────────┘
```

- The **app target** wires concrete persistence (`PokeTrainerLabData`) to the
  abstract repository protocols (`PokeTrainerLabDomain`) inside
  `AppDependencyContainer`, then injects them into use cases and view models.
- `PokeTrainerLabData` depends on `PokeTrainerLabDomain` for the domain types it
  needs to expose; the dependency is one-way.
- The domain package never reaches outward — it doesn't know GRDB exists, it
  doesn't know URLSession exists, and it can be tested with zero infrastructure
  mocks.

## Install

Local package — reference by path from the app:

```swift
.package(path: "../PokeTrainerLabDomain")
```

…and add `PokeTrainerLabDomain` to your target's dependencies.

## Public surface

```
Models/
├── Cards/        PokemonCard, CardIdentity, CardType, CardCategory,
│                 CardRuleMark/Identity, CardFoil, CollectorNumber, CardImages,
│                 PokemonDetails, TrainerDetails, EnergyDetails, CardAttack/
│                 Ability/TextBox/RuleBlock, CardSearchIndex, CardFilter,
│                 CompetitiveTag, CardSourceMetadata, EnergyType, CardLanguage
├── Sets/         Series, CardSet, ExpansionComputedMetadata, ExpansionOwnershipSummary
├── Collection/   CardOwnership, CardCollectionSlot, CollectionSlotIdentity,
│                 CollectionOwnershipSummary, CardCollectionSlotOwnershipSummary
├── Decks/        Deck, DeckCard, DeckSection, DeckFormat, DeckCopyLimit,
│                 DeckValidationIssue, DeckImportLine/Result/ResolvedLine/
│                 ResolutionIssue/ResolutionResult, CardGap, DeckGapAnalysis,
│                 DeckNote, CardRotationAlert, DeckRotationReport
├── Matches/      MatchRecord, MatchOutcome, DeckArchetype, MatchupEntry,
│                 MatchupAssessment, DeckMatchupMatrix
├── Stats/        MatchStatistics, GroupedMatchStatistics
└── Profile/      UserProfile

Repositories/  CardRepository, CardSetRepository, CardOwnershipRepository,
               DeckRepository, DeckNoteRepository, MatchRecordRepository,
               MatchupMatrixRepository, UserProfileRepository

UseCases/
├── Cards/        BuildCardSearchIndexUseCase, FilterCardsUseCase, CardTagBuilder
├── Collection/   BuildCollectionSlotsUseCase, BuildCollectionOwnershipSummaryUseCase,
│                 BuildExpansionMetadataUseCase, BuildExpansionOwnershipSummaryUseCase,
│                 CardSlotOwnershipSummaryUseCase, UpdateCardOwnershipUseCase,
│                 AddCardsToCollectionUseCase
├── Decks/        ResolveDeckCopyLimitUseCase, ValidateDeckUseCase,
│                 ParseDeckImportUseCase, ResolveDeckImportLinesUseCase,
│                 BuildDeckFromResolvedImportUseCase, AnalyzeDeckGapUseCase,
│                 ExportDeckUseCase, DetectDeckRotationUseCase
├── Matches/      RecordMatchUseCase, DeleteMatchUseCase,
│                 UpdateMatchupAssessmentUseCase, LoadDeckMatchupMatrixUseCase,
│                 UpdateDeckNoteUseCase
└── Stats/        ComputeMatchStatisticsUseCase

Errors/        CardRepositoryError, DeckRepositoryError, MatchRecordRepositoryError,
               MatchupMatrixRepositoryError, DeckNoteRepositoryError,
               CardOwnershipRepositoryError, DeckImportError, AnalyzeDeckGapError,
               DeckRotationError
```

## Quick example

```swift
import PokeTrainerLabDomain

// 1. Parse a PTCG Live deck list.
let parsed = ParseDeckImportUseCase().execute(text: pastedText)

// 2. Resolve each line against the card catalog (your concrete CardRepository
//    implementation lives in PokeTrainerLabData or is mocked for tests).
let resolved = try await ResolveDeckImportLinesUseCase().execute(
    lines: parsed.lines,
    repository: cardRepository,
    language: .english
)

// 3. Build a Deck out of resolved lines.
let deck = BuildDeckFromResolvedImportUseCase().execute(
    name: "Pidgeot ex",
    resolvedLines: resolved.resolvedLines,
    unresolvedLines: parsed.lines.filter { line in
        !resolved.resolvedLines.contains(where: { $0.importLine == line })
    }
)

// 4. Validate it for Standard.
let issues = ValidateDeckUseCase().execute(
    deck: deck,
    catalog: cards,
    format: .standard
)

// 5. Record a match outcome played with this deck.
let match = MatchRecord(
    deckID: deck.id,
    opponentArchetype: DeckArchetype(name: "Charizard ex"),
    outcome: .win,
    event: "Local Cup",
    format: .standard
)
try await RecordMatchUseCase().execute(match, repository: matchRecordRepository)

// 6. Pull per-deck win rates whenever the UI needs them.
let stats = ComputeMatchStatisticsUseCase().byDeck(matches: matches)
```

## Design rules

- **Source-agnostic types.** Domain models don't know about TCGDex, Malie or
  GRDB. They represent the app's truth, not any API's shape.
- **Sendable everywhere.** Every type that may cross actor boundaries conforms
  to `Sendable`. Repositories are `Sendable` protocols.
- **Typed errors.** All repository protocols throw concrete `*Error` enums
  defined in `Errors/DomainErrors.swift`. Use cases never throw raw `Error`.
- **No force unwraps.** Anywhere. Audit-grade rule.
- **Use cases are tiny structs.** Each one represents a single, named business
  operation — the orchestrating layer composes them.
- **`Codable` for free.** Every model conforms so the data layer can persist
  it without writing its own mappers; tests can fixture-load JSON snapshots.

## Testing

```bash
swift test
```

65 tests, all pure logic — no mocks of persistence or network needed since the
domain has no such dependencies. In-memory repositories (`InMemoryRepositories.swift`)
satisfy the async repository contracts for use-case tests; everything else is
synchronous logic over value types.

## What's intentionally NOT in this package

These belong to the app target or to `PokeTrainerLabData`:

- `AppLogger` — infrastructure, not domain
- `SyncStateRepository` — sync mechanism owned by the data layer
- `ExpansionMetadataCacheStore` — persistence cache, lives in data
- `ExpansionViewPreferences` + `ExpansionViewPreferencesStore` — UI state
- `ImageDiskCache` / `ImagePrefetchUseCase` — UIKit-dependent, app-only
- HTTP clients, DTOs, GRDB records, JSON mappers
