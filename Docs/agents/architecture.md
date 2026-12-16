# Architecture

Read this when working on: DI container, app startup, environment switching, UserProfile, package layout.

## Module layout (SPM)

```
PokeTrainerLabDomain/   pure business logic — depends on nothing
PokeTrainerLabData/     concrete data layer — depends on GRDB + Domain
App/                    @main, AppDependencyContainer, RootView, BackgroundCardSyncCoordinator
Features/               SwiftUI screens — imports PokeTrainerLabDomain only
DesignSystem/           reusable UI
Data/                   app-only infra (ImageCache, ExpansionViewPrefs) — NOT in package
Domain/                 app-only boundary protocols (sync, Home aggregates,
                        collection import file loading, expansion prefs)
```

The two SPM packages live at the repo root with `Package.swift`. The main app target consumes them as local package dependencies. UIKit-coupled or app-only infrastructure (ImageCache, ExpansionViewPrefs) stays outside the packages.

## Dependency flow

```
App → Features → PokeTrainerLabDomain ← PokeTrainerLabData
```

`App` instantiates `AppDependencyContainer`, which constructs all concrete `PokeTrainerLabData` objects and hands them to `Features` through `init` parameters. **No environment objects, no singletons, no service locators** — everything is constructor-injected.

## AppDependencyContainer

Located at `App/AppDependencyContainer.swift`. Public properties:

| Property | Type | Purpose |
|---|---|---|
| `cardRepository` | `CardRepository` | Card data access (GRDB-backed) |
| `cardSetRepository` | `CardSetRepository` | Set data access |
| `cardOwnershipRepository` | `CardOwnershipRepository` | Ownership tracking |
| `deckRepository` | `DeckRepository` | Deck persistence (file-backed, in-memory fallback) |
| `expansionMetadataCacheStore` | `ExpansionMetadataCacheStore?` | Cached expansion stats |
| `expansionViewPreferencesStore` | `ExpansionViewPreferencesStore` | Per-expansion UI prefs |
| `syncStateRepository` | `SyncStateRepository` | UserDefaults-backed sync state |
| `userProfileRepository` | `any UserProfileRepository` | UserProfile read/write |
| `logger` | `AppLogger` | `ConsoleAppLogger` |
| `imageDiskCache` | `ImageDiskCache?` | App-level image disk cache |
| `database` | `AppDatabase` | GRDB handle, owned by Data package |
| `cardDataSource` | `CardDataSource` | Remote data source — currently `TCGDexCardDataSource` |

Factory methods:
- `makeSyncOrchestrator()` — App-internal actor that pulls from `cardDataSource` and writes via GRDB repos
- `makeCardSyncService()` — Features-facing `CardSyncService` adapter over the orchestrator
- `makeHomeDashboardDataProvider()` — SQL aggregate adapter for Home/diagnostics
- `makeCollectionImportFileLoader()` — Features-facing CSV file loader adapter
- `makePreloadExpansionMetadataUseCase()`
- `makeResolveExpansionMetadataUseCase()`
- `makeImagePrefetchUseCase()` — returns `nil` when `imageDiskCache == nil`
- `eraseDatabase()` — wipes all rows (Settings → Reset)

## AppEnvironment

```swift
enum AppEnvironment {
    case bundled       // AppDatabase.inMemory, no image cache, TCGDex data source
    case remoteCached  // AppDatabase.onDisk(at: …), image cache, TCGDex data source
}
```

**Active environment:** `.remoteCached` — set in `PokeTrainerLabApp.init()`.
**`.bundled`** is for Xcode Previews and UI tests; do not use it as a production path.

Note: both environments use TCGDex as the remote data source. A `MalieCardDataSource` exists in the package but is not wired into `AppDependencyContainer`.

## Loading strategy

The app shows `InitialSyncView` until `SyncStateRepository.isSyncCompleted == true`. The initial sync calls `SyncOrchestrator.syncMetadata(languages:)` (series + sets only — seconds). Cards are synced on-demand per set via `SyncOrchestrator.syncCards(setCode:language:)` when the user opens an expansion. After initial sync, image prefetch runs in a background `.task`. Every screen must remain usable when data is partial or the network is unavailable.

## UserProfile

`UserProfile` lives in `PokeTrainerLabDomain/Sources/PokeTrainerLabDomain/Models/Profile/UserProfile.swift`.
Stored via `UserProfileRepository` (UserDefaults-backed) and loaded synchronously.

`CardLanguage` is a value type with `identifier: String` (BCP 47). Supported identifiers:
`"it-IT"`, `"en-US"`, `"de-DE"`, `"fr-FR"`, `"es-ES"`, `"pt-BR"`. `CardLanguage.appDefault` = `"it-IT"`.

`UserProfileRepository` is synchronous (`load() -> UserProfile`, `save(_:)`). Do not wrap in async — there is no async variant.
