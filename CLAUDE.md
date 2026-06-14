# CLAUDE.md

Guidance for Claude Code when working in this repository. Reflects the actual codebase as of June 2026 — when in doubt, the code is the source of truth, not this file.

---

## Commands

```bash
# First-time setup: installs xcodegen, swiftlint, swiftformat via Homebrew,
# generates the Xcode project, and opens it.
make setup

# Regenerate Xcode project after editing project.yml (required after any project.yml change).
make generate

# Run SwiftLint across all source directories.
make lint

# Run SwiftFormat across App, DesignSystem, Domain, Data, Features, Tests.
make format

# Open the project in Xcode.
make open

# Delete PokeTrainerLab.xcodeproj and all Xcode derived data for this project.
make clean
```

Tests run from Xcode (`Cmd+U`) or via:
```bash
xcodebuild test -scheme PokeTrainerLab CODE_SIGNING_ALLOWED=NO \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.4.1'
```

Always run `make generate` after editing `project.yml`. Always run `make lint` before closing a task.

---

## Directory Structure

```
App/            Entry point, root wiring, L10n namespace
  PokeTrainerLabApp.swift          @main app, creates AppDependencyContainer(.remoteCached)
  AppDependencyContainer.swift     Wires all dependencies; single source of truth for the object graph
  AppEnvironment.swift             enum { .bundled, .remoteCached }
  RootView.swift                   Tab bar and navigation root
  L10n.swift                       Empty enum namespace — all keys live in L10n+*.swift files
  L10n+Common.swift                Tab labels, shared error/ok strings

Domain/         Business logic only — zero framework dependencies
  Models/       PokemonCard, CardIdentity, CardOwnership, CardLanguage, CardFoil,
                CardSet, Series, Deck, DeckCard, UserProfile, CardSearchIndex,
                EnergyDetails, EnergyCardKind, CardType, CardRarity, CardRuleBlock, …
  Repositories/ Protocol definitions for all data access
  UseCases/     FilterCardsUseCase, ParseDeckImportUseCase, ValidateDeckUseCase,
                BuildCardSearchIndexUseCase, CardTagBuilder,
                BuildCollectionSlotsUseCase, CardSlotOwnershipSummaryUseCase,
                ExportDeckUseCase, AddCardsToCollectionUseCase, …
  Services/     AppLogger protocol

Data/           Concrete implementations — may import GRDB, Foundation, UIKit
  Database/     AppDatabase (GRDB), record types, GRDBCardRepository,
                GRDBCardSetRepository, InitialSyncUseCase, ChangeLanguageUseCase,
                OwnershipMigrationUseCase
  Malie/        MalieHTTPClient, MalieRemoteExpansionLoader, DTOs (MalieCardDTO, …)
  Mappers/      MalieCardMapper, PokemonCardRecordMapper, CardSetRecordMapper
  ImageCache/   ImageDiskCache (actor), CachedAsyncImage env key,
                ImagePrefetchUseCase, ImagePrefetchCoordinator
  Preferences/  ExpansionViewPrefsStore (UserDefaults-backed)
  ExpansionMetadata/  FileExpansionMetadataCacheStore
  Ownership/    FileCardOwnershipRepository, InMemoryCardOwnershipRepository
  Decks/        FileDeckRepository, InMemoryDeckRepository
  Local/        UserDefaultsUserProfileRepository, UserDefaultsSyncStateRepository
  Mock/         MockCardRepository, MockCardSetRepository (bundled env / previews)
  Logging/      ConsoleAppLogger (os.Logger wrapper)

Features/       SwiftUI screens — each folder owns its ViewModel and L10n extension
  Collection/   CollectionView + CollectionViewModel, expansion grid
    Expansion/  ExpansionView + ExpansionViewModel, slot grid
    Components/ CollectionSlotThumbnailView, CollectionSetCardView, …
  Search/       SearchView + SearchViewModel
  Decks/        DecksView + DecksViewModel
    DeckDetail/ DeckDetailView + DeckDetailViewModel
    DeckImport/ DeckImportView + DeckImportViewModel
  CardDetail/   CardDetailView + CardDetailViewModel, fullscreen sheet
    Components/ CardDetailHeroView, CardRulesView, PokemonDetailsView, …
  Home/         HomeView + HomeViewModel
  Settings/     SettingsView + UserProfileViewModel
  InitialSync/  InitialSyncView + InitialSyncViewModel
  Sets/         SetsView (placeholder)

DesignSystem/   Reusable UI — no business logic
  Tokens/       PTLColors, PTLSpacing, PTLCornerRadius, PTLFonts
  Components/   CachedAsyncImage, PTLBadge, PTLCardContainer, PTLSkeletonCard,
                PTLOwnershipBadge, PTLVariantBadge, PTLInlineLoadingText,
                PTLExpansionHeaderCard, PTLSettingsSectionCard, …
  Modifiers/    SwiftUI view modifiers
  Extensions/   Color, View, String extensions

Resources/
  sets_metadata.json   Bundled catalog (series → sets → languages → Malie paths)
  Localizable.xcstrings  Swift Strings Catalog (all app strings, 6 languages)
  Assets.xcassets

Tests/PokeTrainerLabTests/
  Domain/       UseCases, Mappers, Model logic tests
  Data/         Database, repository, HTTP client tests

Docs/           Obsidian product/architecture docs — not consumed by the compiler
```

---

## Architecture

### Dependency flow

```
App → Features → Domain ← Data
```

`App` instantiates `AppDependencyContainer`, which constructs all concrete `Data` objects and hands them to `Features` through `init` parameters. **No environment objects, no singletons, no service locators** — everything is constructor-injected.

### AppDependencyContainer

Single class constructed once in `PokeTrainerLabApp`. Public properties:

| Property | Type | Purpose |
|---|---|---|
| `cardRepository` | `CardRepository` | Card data access |
| `cardSetRepository` | `CardSetRepository` | Set + series data access |
| `cardOwnershipRepository` | `CardOwnershipRepository` | Ownership tracking |
| `deckRepository` | `DeckRepository` | Deck persistence |
| `expansionViewPreferencesStore` | `ExpansionViewPrefsStore` | Per-expansion UI prefs |
| `syncStateRepository` | `SyncStateRepository` | Initial sync state (UserDefaults) |
| `userProfileRepository` | `any UserProfileRepository` | UserProfile read/write |
| `imageDiskCache` | `ImageDiskCache?` | Optional image disk cache |
| `imagePrefetchCoordinator` | `ImagePrefetchCoordinator` | Prefetch progress bridge |
| `logger` | `AppLogger` | ConsoleAppLogger |

Factory methods (create a new instance on every call):
- `makeInitialSyncUseCase()` — for the sync screen
- `makeChangeLanguageUseCase()` — for language switch
- `makePreloadExpansionMetadataUseCase()` — for CollectionViewModel
- `makeResolveExpansionMetadataUseCase()` — for ExpansionViewModel
- `makeImagePrefetchUseCase()` — returns `nil` when no image cache
- `makeOwnershipMigrationUseCase()` — one-time migration from legacy file storage
- `eraseDatabase()` — wipes and re-migrates GRDB
- `resetSync()` — resets `SyncStateRepository`

### AppEnvironment

```swift
enum AppEnvironment {
    case bundled       // MockCardRepository + MockCardSetRepository, in-memory DB
    case remoteCached  // GRDBCardRepository + GRDBCardSetRepository, disk DB + Malie remote
}
```

**Active environment:** `.remoteCached` — hardcoded in `PokeTrainerLabApp.init()`.
**`.bundled`** is for Xcode Previews and UI tests; do not use it as a production path.

### Loading strategy

The app shows `InitialSyncView` until `SyncStateRepository.isSyncCompleted == true`. After that, `RootView` is displayed and image prefetch runs in a background `.task`. Every screen must remain usable when data is partial or the network is unavailable.

---

## GRDB Schema

Database file: `~/Library/Application Support/PokeTrainerLab/poketrainerlab.sqlite`
Current migration: **v1** (single migration block; `eraseDatabaseOnSchemaChange = true` in DEBUG builds)

### Tables

#### `series`
| Column | Type | Constraints |
|---|---|---|
| `id` | TEXT | PK |
| `namesJSON` | TEXT | NOT NULL — `{"it-IT": "...", "en-US": "..."}` |
| `sortOrder` | INTEGER | NOT NULL |

#### `cardSet`
| Column | Type | Constraints |
|---|---|---|
| `code` | TEXT | PK — Malie set code (e.g. `"sv10"`) |
| `series_id` | TEXT | NOT NULL, FK → `series.id` CASCADE |
| `abbr` | TEXT | NOT NULL — short abbreviation (e.g. `"DRI"`) |
| `release_date` | TEXT | NOT NULL — ISO 8601 |
| `type` | TEXT | NOT NULL — `"main"` or `"special"` |
| `main_set_count` | INTEGER | NOT NULL — non-secret card count |
| `master_set_variants_json` | TEXT | NOT NULL — `["reverseHolo", "pokeBallHolo"]` |
| `is_prerelease` | BOOLEAN | NOT NULL |
| `symbol_url` | TEXT | nullable |
| `sync_version` | INTEGER | NOT NULL |
| `sort_order` | INTEGER | NOT NULL |

#### `cardSetLanguage`
| Column | Type | Constraints |
|---|---|---|
| `set_code` | TEXT | PK (composite with `language`), FK → `cardSet.code` CASCADE |
| `language` | TEXT | PK (composite) — BCP 47 identifier e.g. `"it-IT"` |
| `name` | TEXT | NOT NULL — localized set name |
| `malie_path` | TEXT | NOT NULL — e.g. `"v0.1.9.12/sv10.it-IT.json"` |
| `malie_hash` | TEXT | NOT NULL — MD5 hash of the Malie JSON file |
| `logo_url` | TEXT | nullable |

#### `pokemonCard`
| Column | Type | Constraints |
|---|---|---|
| `id` | TEXT | PK (composite with `language`) — `variantID` |
| `language` | TEXT | PK (composite) |
| `set_code` | TEXT | NOT NULL, FK → `cardSet.code` CASCADE |
| `deck_limit_id` | TEXT | NOT NULL — canonical en-US name |
| `name` | TEXT | NOT NULL — localized name |
| `card_type` | TEXT | NOT NULL — `"pokemon"`, `"trainer"`, `"energy"` |
| `regulation_mark` | TEXT | nullable — `"A"` … `"I"` |
| `foil_type` | TEXT | nullable |
| `foil_mask` | TEXT | nullable |
| `card_data_json` | TEXT | NOT NULL — full raw Malie JSON for re-parsing |

Indexes: `(set_code, language)`, `(deck_limit_id)`, `(name)`

#### `cardOwnership`
| Column | Type | Constraints |
|---|---|---|
| `variant_id` | TEXT | PK |
| `regular_count` | INTEGER | NOT NULL, DEFAULT 0 |
| `foil_count` | INTEGER | NOT NULL, DEFAULT 0 |
| `etched_count` | INTEGER | NOT NULL, DEFAULT 0 |

> **Note:** In DEBUG builds, `DatabaseMigrator.eraseDatabaseOnSchemaChange = true` — the database is automatically wiped if the schema changes. Never add a new migration without incrementing the version string (next: `"v2"`).

---

## Sync and Multilingual

### InitialSyncUseCase

Full pipeline (in order):

1. **Load catalog** — reads bundled `Resources/sets_metadata.json` into `SetMetadataCatalogDTO`
2. **Populate metadata** — writes all `SeriesRecord`, `CardSetRecord`, and `CardSetLanguageRecord` rows in one GRDB write transaction
3. **Report `.loadingMetadata` progress** via `onProgress` callback
4. **Filter by language** — builds `[(CardSet, SetMetadataDTO)]` for the requested `CardLanguage`
5. **Download with concurrency** — `withTaskGroup` capped at 4 concurrent tasks:
   - Fetches raw JSON from Malie via `MalieRemoteExpansionLoader`
   - Decodes `[MalieCardDTO]` + raw `[[String: Any]]`
   - Maps each DTO to `PokemonCardRecord` via `MalieCardMapper`
   - Upserts in batches of 50 inside a GRDB write transaction
   - Counts skipped cards (mapping failures)
   - Reports `.downloadingCards` progress after each set
6. **Report `.finalizing` progress**
7. **Mark complete** — calls `SyncStateRepository.markSyncCompleted(version:)` if ≥1 set succeeded
8. **Returns** `InitialSyncResult(totalSets:, failedSets:, skippedCards:)`

Errors are per-set: a failed set is logged and added to `failedSets`; other sets continue.

### ChangeLanguageUseCase

1. Queries `SELECT DISTINCT language FROM pokemonCard` to get already-downloaded languages
2. If the target language is already present: updates `UserProfile.cardLanguage` via `userProfileRepository.save(_:)` and returns
3. If not: runs `InitialSyncUseCase.execute(language:onProgress:)` for the new language
4. On success: updates and saves `UserProfile.cardLanguage`

### sets_metadata.json structure

This bundled file drives which sets the app knows about. Update it to add new sets.

```json
{
  "version": 1,
  "series": [
    {
      "id": "scarlet_violet",
      "names": {
        "it-IT": "Scarlatto e Violetto",
        "en-US": "Scarlet & Violet",
        "de-DE": "Karmesin und Purpur",
        "fr-FR": "Écarlate et Violet",
        "es-ES": "Escarlata y Púrpura",
        "pt-BR": "Escarlate e Violeta"
      },
      "sets": [
        {
          "malieCode": "sv10",
          "abbr": "DRI",
          "releaseDate": "2025-05-30",
          "type": "main",
          "mainSetCount": 236,
          "masterSetVariants": ["reverseHolo", "pokeBallHolo", "masterBallHolo"],
          "isPrerelease": false,
          "symbol": null,
          "languages": {
            "it-IT": {
              "name": "Rivali Predestinati",
              "maliePath": "v0.1.9.12/sv10.it-IT.json",
              "malieHash": "a902e1b2e3640a8420a40fa5cbe6a6bb",
              "logoURL": null
            },
            "en-US": { ... }
          }
        }
      ]
    }
  ]
}
```

**To add a new set:** append an entry to the correct `series.sets[]` array with all six language entries. Increment `version`. On next launch, `InitialSyncUseCase` will pick it up and sync it.

**`type`:** `"main"` = numbered main set; `"special"` = promos, tins, etc.
**`mainSetCount`:** total non-secret cards — used for master set completion calculations.
**`masterSetVariants`:** the extra slot types that appear in master set mode beyond regular.
**`malieHash`:** MD5 of the Malie JSON file — used to detect upstream changes (not yet enforced client-side).

---

## Image Cache

### ImageDiskCache

```swift
actor ImageDiskCache {
    init(directory: URL, session: URLSession = .shared)

    func image(for url: URL) async throws -> UIImage  // fetch or download
    func prefetch(url: URL) async -> Bool              // download-only, returns success
    func isCached(url: URL) -> Bool                   // sync, safe to call from any actor
    var cachedCount: Int { get }                       // number of cached files
    func clearCache() throws                           // deletes all cached files
}
```

Storage path: `~/Library/Application Support/ImageCache/`
Cache key: SHA-256 of the URL string → hex filename (no extension).
The `session` param uses a 15 s request timeout / 30 s resource timeout by default.

**Rules:**
- Always access via `@Environment(\.imageDiskCache)` — it is injected into the SwiftUI environment in `PokeTrainerLabApp`.
- Never create a second `ImageDiskCache` instance; there is exactly one, owned by `AppDependencyContainer`.
- `imageDiskCache` is `nil` in the `.bundled` environment — guard before use.

### CachedAsyncImage

`DesignSystem/Components/Core/CachedAsyncImage.swift`

```swift
CachedAsyncImage(url: card.images.front) { phase in
    switch phase {
    case .success(let image): image.resizable()
    case .failure: Image("card_placeholder")
    case .empty: ProgressView()
    @unknown default: EmptyView()
    }
}
```

Reads `@Environment(\.imageDiskCache)`. If the cache exists and the image is on disk, it loads synchronously inside a `.task(id: url)`. Falls back to `URLSession.shared` if the cache is absent. **Never use `AsyncImage` directly** — it bypasses the disk cache.

### ImagePrefetchUseCase / ImagePrefetchCoordinator

`ImagePrefetchUseCase` is created via `AppDependencyContainer.makeImagePrefetchUseCase()` (returns `nil` when no cache). It loads all cards from each set, collects front-image URLs, skips already-cached ones, then downloads in parallel (max 6 concurrent tasks, `.background` priority).

`ImagePrefetchCoordinator` is `@Observable` and bridges progress updates from the use case to the UI. It is passed by reference to `CollectionView` and exposed via `imagePrefetchCoordinator.progress: ImagePrefetchProgress?`.

**Do not call `ImagePrefetchUseCase.execute` from a ViewModel** — it is called from `PokeTrainerLabApp.body` in a `.task` tied to `isSyncComplete`. Coordinate progress display through `ImagePrefetchCoordinator`.

---

## Card Identity Model

Three distinct identity levels — confusing them is a bug:

| Field | Source in Malie JSON | Domain property | Used for |
|---|---|---|---|
| `variantID` | `ext.tcgl.cardID` | `card.identity.variantID`, `card.id` | Physical variant — images, foil type, ownership records, database PK |
| `functionalCardID` | `ext.tcgl.archetypeID` | `card.identity.functionalCardID` | Grouping equivalent printings of the same card |
| `deckLimitID` | Canonical en-US card name | `card.identity.deckLimitID` | Deck copy-limit validation (DB indexed column `deck_limit_id`) |

**Rules:**
- Ownership (`CardOwnershipRecord`) is keyed on `variantID`.
- Deck validation **must use `deckLimitID`**, never `variantID` or `functionalCardID`.
- Images are fetched by `variantID`-derived URL — see `card.images.front`.

### Energy card special handling

`CardType.energy` alone is insufficient for deck validation. Always check `energyDetails.kind`:

```swift
// correct
if card.cardType == .energy, card.energyDetails?.kind == .basic {
    // Basic Energy — unlimited copies allowed in a deck
}
// incorrect — treats special energy as unlimited
if card.cardType == .energy { ... }
```

`EnergyCardKind` cases: `.basic` (unlimited), `.special` (copy-limited, usually 4), `.unknown`.

---

## User Profile

`UserProfile` is stored via `UserProfileRepository` (UserDefaults-backed) and loaded synchronously:

```swift
struct UserProfile: Codable {
    var cardLanguage: CardLanguage   // which language cards are displayed in
    var appLanguage: String          // UI language code ("it", "en", …)
    var competitiveFormat: DeckFormat // .standard | .expanded
    
    static let `default` = UserProfile(
        cardLanguage: .appDefault,   // "it-IT"
        appLanguage: Locale.current.language.languageCode?.identifier ?? "it",
        competitiveFormat: .standard
    )
}
```

`CardLanguage` is a value type with an `identifier: String` (BCP 47). Supported identifiers:
`"it-IT"`, `"en-US"`, `"de-DE"`, `"fr-FR"`, `"es-ES"`, `"pt-BR"`.
`CardLanguage.appDefault` = `"it-IT"`.

**How to read `cardLanguage` in repositories and ViewModels:**

```swift
// In a ViewModel init or load():
let language = userProfileRepository.load().cardLanguage
let sets = try await cardSetRepository.setsBySeries(language: language)
```

`UserProfileRepository` is synchronous (`load() -> UserProfile`, `save(_:)`). Do not wrap in async — there is no async variant.

---

## SwiftUI Conventions

### ViewModel pattern

```swift
@Observable @MainActor final class FooViewModel {
    // Stored dependencies: @ObservationIgnored so @Observable doesn't track them
    @ObservationIgnored private let cardRepository: CardRepository
    @ObservationIgnored private let logger: AppLogger?

    // Published state: plain vars, observed automatically by @Observable
    private(set) var items: [PokemonCard] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    // Tasks that need deinit cancellation: nonisolated(unsafe) required because
    // deinit is not actor-isolated in Swift 5.10
    @ObservationIgnored nonisolated(unsafe) private var loadTask: Task<Void, Never>?

    init(cardRepository: CardRepository, logger: AppLogger? = nil) {
        self.cardRepository = cardRepository
        self.logger = logger
    }

    func load() async {
        loadTask?.cancel()
        isLoading = true
        do {
            items = try await cardRepository.cards()
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    deinit { loadTask?.cancel() }
}
```

**Never use `ObservableObject` / `@Published`** — the codebase is fully on `@Observable` (iOS 17+).

### Concurrency rules

| Pattern | Use | Forbidden |
|---|---|---|
| `.task { await vm.load() }` | Preferred for view lifecycle async work | — |
| `Task { @MainActor in ... }` | Bridge from non-isolated callback to main actor | — |
| `[weak viewModel]` | In escaping closures that capture the VM | — |
| `Task.detached` | Only when explicitly needed to escape actor isolation | Never as a default |
| `nonisolated(unsafe)` | Only for properties accessed in `deinit` | Never for regular mutation |
| `@MainActor.assumeIsolated` | Never in deinit — `deinit` isolation is not guaranteed | — |

Do not use `.onAppear { Task { } }` — use `.task { }` instead (auto-cancelled on disappear).

### Strings: L10n pattern

The SwiftLint rule `no_hardcoded_strings` fires on `Text("literal with 3+ chars")`. Every user-facing string must go through `L10n`:

```swift
// ✅ Correct
Text(L10n.Common.Tab.collection)
Text(L10n.CardDetail.trainerDetailsTitle)

// ✅ Also acceptable — bypasses regex, for technical/composed strings
Text(verbatim: "\(card.setCode) · \(card.collectorNumber.full)")
Text(count, format: .number)          // for plain integers

// ❌ Triggers warning
Text("Dettagli Trainer")
Text("\(count) carte")
```

**Adding a new L10n key:**
1. Add a `static let` to the appropriate `L10n+Feature.swift` in the feature folder.
2. Add the key to `Resources/Localizable.xcstrings` with translations for all 6 languages.

```swift
// Features/Foo/L10n+Foo.swift
extension L10n {
    enum Foo {
        static let title = String(localized: "foo.title")
    }
}
```

### Colors

Use only `PTLColors` semantic tokens. Never hardcode RGB values or use `.black`/`.white` directly — they break dark mode.

| Token | Use |
|---|---|
| `PTLColors.accent` / `PTLColors.binderBlue` | Primary interactive color |
| `PTLColors.primaryText` | Main body text (`Color.primary`) |
| `PTLColors.secondaryText` | Secondary / captions (`Color.secondary`) |
| `PTLColors.appBackground` | Full-screen background |
| `PTLColors.cardBackground` | Card/list cell backgrounds |
| `PTLColors.variantBadgeBackground` / `variantBadgeText` | Foil variant badges |
| `PTLColors.success` | Positive state |
| `PTLColors.amber` / `PTLColors.warning` | Warning state |

### Images

Always use `CachedAsyncImage` from `DesignSystem/`. Never use `AsyncImage` — it bypasses the disk cache and will re-download on every render.

```swift
// ✅
CachedAsyncImage(url: card.images.front) { phase in ... }

// ❌
AsyncImage(url: card.images.front)
```

---

## Error Handling Policy

### Data layer (repositories, use cases)

- All async operations `throw` typed errors.
- Named error enums per module: `InitialSyncError`, `GRDBCardRepositoryError`, `MalieRemoteError`, `FileDeckRepositoryError`, etc.
- `try?` is acceptable only for truly optional side effects (e.g., cache cleanup, non-critical file writes) — never for core data operations.
- Log every caught error via `logger.error(...)` before swallowing or rethrowing.

### ViewModels

- Catch errors in `do { ... } catch { errorMessage = ... }` and expose them as `var errorMessage: String?`.
- Never propagate raw `Error` types to SwiftUI views.
- Never call `fatalError` or `preconditionFailure` in production paths.
- Never use `print()` — see Logging section.

### Forbidden patterns

```swift
// ❌ Never do this
fatalError("Unexpected state")
try! decoder.decode(...)
let x = try? riskyOperation()  // only acceptable for side-effect ops
print("debug info")
```

---

## Logging

`AppLogger` is the only approved logging mechanism:

```swift
protocol AppLogger {
    func debug(_ message: String)
    func info(_ message: String)
    func warning(_ message: String)
    func error(_ message: String)
}
```

Implementation: `ConsoleAppLogger` wraps `os.Logger` (subsystem = bundle ID, category = `"App"`).

**Injection pattern:** `AppLogger?` is passed as an optional `init` parameter to every use case and repository. Never store it as a global or access it as a singleton.

```swift
// ✅ Constructor injection
struct MyUseCase {
    let logger: AppLogger?
    func execute() { logger?.info("done") }
}
```

SwiftLint enforces `no_bare_print` — `print()` in source files is a warning. Use `logger.debug()` for temporary diagnostics (remove before merging).

---

## Testing

### Structure

```
Tests/PokeTrainerLabTests/
  Domain/
    Mappers/         MalieCardMapper tests
    UseCases/        FilterCards, ValidateDeck, ParseDeckImport, BuildSearchIndex, …
    Ownership/       BuildCollectionOwnershipSummaryUseCase, BuildExpansionOwnershipSummaryUseCase
  Data/
    Database/        AppDatabase schema, GRDBCardRepository, CardSetRecordMapper, …
    Malie/           MalieHTTPClient, MalieCardMapper, DTOs
    ExpansionMetadata/ Cache store tests
```

### GRDB in-memory database

```swift
let db = try AppDatabase.makeEmpty()  // in-memory DatabaseQueue
```

Use this in any test that exercises database code. It runs migrations automatically; schema is identical to the production database.

### TestPokemonCardFactory

```swift
// Tests/PokeTrainerLabTests/Domain/TestPokemonCardFactory.swift
TestPokemonCardFactory.make(
    id: "sv10-001-it",
    name: "Bulbasaur",
    cardType: .pokemon,
    setCode: "sv10",
    collectorNumber: "001/236",
    functionalCardID: "arch-001",
    deckLimitID: "Bulbasaur"
    // optional: regulationMark, ruleIdentity, foil, energyDetails
)
```

Also available: `TestPreviewFactory` in `DesignSystem/PreviewSupport/` for SwiftUI previews.

### Coverage targets

| Layer | Target |
|---|---|
| `Domain/Models` | ~80% |
| `Domain/UseCases` | ~90%; 100% for ValidateDeck, ParseDeckImport |
| `Data/Mappers` | ~80% |
| `Data/Malie` (HTTP + parsing) | ~80% |
| SwiftUI views / ViewModels | Not a priority |

---

## Definition of Done

Before marking any task as complete, verify all of the following:

- [ ] **Build passes** — zero errors, zero new SwiftLint warnings
- [ ] **No hardcoded strings** — every `Text(...)` with 3+ chars uses `L10n.*`, `Text(verbatim:)`, or `Text(count, format: .number)`
- [ ] **No banned patterns** — no `force_cast`, no `force_try`, no `print()`, no `fatalError` in non-test code
- [ ] **Line length** — all lines ≤ 140 chars (warning threshold); no line > 180 chars (error)
- [ ] **ViewModel pattern** — new ViewModels use `@Observable @MainActor final class`, not `ObservableObject`
- [ ] **Concurrency** — async code uses `.task {}` not `.onAppear { Task {} }`; no `Task.detached` without justification
- [ ] **Colors** — only `PTLColors` tokens; no raw RGB, no `.black`/`.white`
- [ ] **Images** — `CachedAsyncImage` only, never `AsyncImage`
- [ ] **Error handling** — errors are logged before being swallowed; ViewModels expose `errorMessage: String?` to views
- [ ] **Logger** — injected via `init`, not accessed as a global
- [ ] **Tests pass** — `xcodebuild test` green (currently 102 tests)
- [ ] **Coverage maintained** — new Domain/UseCase code has test coverage
- [ ] **`make lint` clean** — run locally before considering the task done
- [ ] **project.yml unchanged or regenerated** — if `project.yml` was edited, `make generate` was run
