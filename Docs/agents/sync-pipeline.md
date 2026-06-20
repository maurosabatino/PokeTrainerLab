# Sync Pipeline

Read this when working on: data sync, language switch, `SyncOrchestrator`, remote data sources.

Lives in `PokeTrainerLabData/Sources/PokeTrainerLabData/Sync/`. No bundled catalog file — series/sets/cards are pulled live from the data source (currently TCGDex).

## SyncOrchestrator

Public actor with three increasingly-heavy entry points:

```swift
public actor SyncOrchestrator {
    init(dataSource: CardDataSource, database: AppDatabase,
         deltaStrategy: SyncDeltaStrategy = HashEqualityDeltaStrategy())

    func syncMetadata(languages: [CardLanguage]) async -> SyncResult
    func syncCards(setCode: String, language: CardLanguage) async -> SyncResult
    func syncCatalog(languages: [CardLanguage]) async -> SyncResult
}
```

### `syncMetadata(languages:)` — InitialSync default

Series + sets only. ~tens of HTTP requests per language. Completes in seconds. Run this at startup before showing the catalogue. Per-language failures are isolated.

### `syncCards(setCode:language:)` — on-demand

Cards for ONE set in ONE language. Call this when the user opens an expansion that has no cards persisted yet.

### `syncCatalog(languages:)` — rarely used

Metadata + every card in every set, across every requested language. Tens of thousands of HTTP requests for TCGDex's full catalogue. Reserve for explicit pre-download flows; never call from startup-blocking screens.

## SyncDeltaStrategy

Default: `HashEqualityDeltaStrategy`. Skips upserts when the remote row's hash matches the persisted row. Per-record decision means partial deltas write only what changed.

## SyncResult

Returned by every entry point. Fields:
- `provider: String` — id of the data source (e.g. `"tcgdex"`)
- `languages: [CardLanguage]`
- `seriesUpserted`, `seriesSkipped`, `setsUpserted`, `setsSkipped`, `cardsUpserted`, `cardsSkipped` — counters
- `failures: [SyncFailure]` — each tagged with `stage` (`.series` | `.sets` | `.cards`), `language`, optional `setCode`, and a message
- `hasFailures: Bool` — convenience

## CardDataSource

Protocol in `PokeTrainerLabData/Sources/PokeTrainerLabData/DataSources/Protocols/CardDataSource.swift`. Implementations:
- `TCGDexCardDataSource` — wired in `AppDependencyContainer` (production default)
- `MalieCardDataSource` — present in the package but not wired

Both implement `fetchSeries(language:)`, `fetchSets(language:)`, `fetchCards(setCode:language:)`, plus `providerID: String`.

## Language switch

There is no dedicated `ChangeLanguageUseCase` anymore. To add a new language:
1. Update `UserProfile.cardLanguage` via `userProfileRepository.save(_:)`.
2. Call `syncOrchestrator.syncMetadata(languages: [newLanguage])` to populate series + sets for that language.
3. Cards are synced on-demand per expansion as the user navigates.
