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

Default: `HashEqualityDeltaStrategy`. Skips upserts when the remote row's hash matches the persisted row. Per-record decision means partial deltas write only what changed. Pricing rows follow the same rule (compared by variantID, only changed rows written). Fetching is not incremental: the data source exposes no per-card hash/ETag, so a set sync downloads the set and skips unchanged writes.

## SyncResult

Returned by every entry point. Fields:
- `provider: String` — id of the data source (e.g. `"tcgdex"`)
- `languages: [CardLanguage]`
- `seriesUpserted`, `seriesSkipped`, `setsUpserted`, `setsSkipped`, `cardsUpserted`, `cardsSkipped` — counters
- `failures: [SyncFailure]` — each tagged with `stage` (`.series` | `.sets` | `.cards`), `language`, optional `setCode`, and a message
- `coverage: [SyncCoverage]` — expected vs obtained per scope/set/language, with aggregated `SyncDetailFailure`s; detail failures are never silently dropped
- `hasFailures: Bool` — convenience
- `isPartial: Bool` — some expected data is missing (including best-effort scopes)
- `isComplete: Bool` — safe to checkpoint as fully synced: no stage failures and every required scope reached the completeness threshold (100% by default)

## CardDataSource

Protocol in `PokeTrainerLabData/Sources/PokeTrainerLabData/DataSources/Protocols/CardDataSource.swift`. Implementations:
- `TCGDexCardDataSource` — wired in `AppDependencyContainer` (production default)
- `MalieCardDataSource` — present in the package but not wired

Both implement `fetchSeries(language:)`, `fetchSets(language:)`, `fetchCards(setCode:language:)`, plus `providerID: String`. Fetches return `SyncFetchOutcome` so partial detail failures travel with the value instead of being absorbed by `try?`/`compactMap`.

## Language switch

There is no dedicated `ChangeLanguageUseCase` anymore. To add a new language:
1. Update `UserProfile.cardLanguage` via `userProfileRepository.save(_:)`.
2. Call `syncOrchestrator.syncMetadata(languages: [newLanguage])` to populate series + sets for that language.
3. Cards are synced on-demand per expansion as the user navigates.

## Offline/background downloads

`App/OfflineDownloadManager.swift` owns system execution. `BackgroundCardSyncCoordinator` is the shared
foreground/background pipeline, driven by `BackgroundDownloadConfiguration`. Per set it downloads card data,
then the set logo/symbol, then card artwork ONLY if that set was explicitly opted in
(`ImageDownloadPolicy`, 2026-12-19): the default payload is data + branding, artwork is on demand for visible
cards and prefetched for the open Expansion set. Branding failures are logged and never fail the data
checkpoint; opted-in artwork failures are reported like before.

- Settings → Offline download is an explicit user action. On iOS 26+ it submits a `BGContinuedProcessingTaskRequest`,
  updates system progress per card response/image, and can continue when the person switches apps or locks the screen.
- `BGProcessingTaskRequest` schedules network-dependent resumption at iOS's discretion. A finite UIApplication
  background lease provides handoff time when no continued-processing task is running.
- Force-quitting the app stops execution. Completed sets and cached images remain reusable after reopening.
- A Stop action (including continued-task expiration, which cannot be distinguished from system UI cancellation)
  pauses automatic bulk downloads until the person explicitly resumes. Ordinary processing-task expiration retains
  the resume request and cooperatively cancels current network work.
- `Data/Sync/OfflineDownloadState.swift` stores request/language/pause, set hash/count checkpoints, per-set
  branding completion and the per-set card-image opt-in in injected UserDefaults. No database schema change
  is required. An absent opt-in key (legacy pending request) means data + branding only. Branding success is
  persisted per set signature and branding failure is negative-cached for 7 days, so a launch with nothing
  pending publishes no progress and retries no network for sets with no published logo; clearing the image
  cache clears the branding markers, so no false completion survives an empty cache. Existing imported finish variants do not inflate
  completeness. Settings shows cache bytes split logos/symbols vs card images and clears with confirmation.
- TCGDex exposes optional `CardDataSourceDownloadProgressReporting`. Missing canonical English cards, transport
  failures and cancellation cannot produce a successful partial set. Genuine missing translations (404) still fall
  back to English. `syncCards` checks cancellation before persistence.
- Background modes and permitted identifiers live in `Resources/Info.plist`; the BackgroundTasks framework is in
  `project.yml`. Register handlers once during application initialization, before launch completes.

Apple references: [continued processing](https://developer.apple.com/documentation/backgroundtasks/performing-long-running-tasks-on-ios-and-ipados),
[processing requests](https://developer.apple.com/documentation/backgroundtasks/bgprocessingtaskrequest).
