# Testing

Read this when working on: writing/running tests, factories, GRDB or fixture-driven tests.

## Test layout

```
PokeTrainerLabDomain/Tests/PokeTrainerLabDomainTests/
  Cards/                BuildCardSearchIndex, FilterCards
  Collection/           BuildCollectionSlots, Ownership
  Decks/                AnalyzeDeckGap, BuildDeckFromResolvedImport,
                        DetectDeckRotation, ExportDeck, ParseDeckImport,
                        ResolveDeckImportLines, ValidateDeck
  Matches/              MatchupAndNotes, RecordMatch
  Stats/                ComputeMatchStatistics
  InMemoryRepositories.swift  Domain-only test doubles
  TestCardFactory.swift       Card builder

PokeTrainerLabData/Tests/PokeTrainerLabDataTests/
  Mappers/              MalieMapperTests, TCGDexMapperTests
  Persistence/          RepositoryTests (uses AppDatabase.inMemory)
  Sync/                 SyncOrchestratorTests, CloudSyncTests
  Fixtures/             *.json — copied as bundle resources
  FixtureLoader.swift

Tests/PokeTrainerLabTests/
  Data/ExpansionMetadata/  FileExpansionMetadataCacheStoreTests (app-level)
```

## Test factories

- **`TestCardFactory.make(…)`** — in `PokeTrainerLabDomain/Tests/PokeTrainerLabDomainTests/TestCardFactory.swift`. Defaults for every field; override only what the test needs.
- **`InMemoryRepositories`** — Domain test doubles (no GRDB). Use when the test doesn't care about persistence.
- **`FixtureLoader`** — Data package, loads `Fixtures/*.json` (Malie/TCGDex sample payloads) as bundle resources.
- **`TestPreviewFactory`** — in `DesignSystem/PreviewSupport/`, for SwiftUI previews only (not tests).

## GRDB in tests

```swift
let database = try AppDatabase.inMemory()
let repo = GRDBCardRepository(database: database)
```

`AppDatabase.inMemory()` runs migrations automatically; schema is identical to production. Each test gets a fresh isolated DB.

## Running tests

The Xcode scheme builds the two SPM packages and the app together. From the IDE: `Cmd+U`. From the CLI:

```bash
xcodebuild test -scheme PokeTrainerLab CODE_SIGNING_ALLOWED=NO \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.4.1'
```

The packages can also be tested in isolation with `swift test` from inside `PokeTrainerLabDomain/` or `PokeTrainerLabData/`.

## Coverage targets

| Layer | Target |
|---|---|
| Domain Models | ~80% |
| Domain UseCases | ~90%; 100% for `ValidateDeckUseCase`, `ParseDeckImportUseCase` |
| Data Mappers (Malie/TCGDex) | ~80% |
| Data Sync (`SyncOrchestrator`) | ~80% |
| GRDB repositories | ~80% (integration tests with in-memory DB) |
| SwiftUI views / ViewModels | Not a priority |
