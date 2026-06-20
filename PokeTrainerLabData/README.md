# PokeTrainerLabData

Pure-Swift data layer for a competitive Pokémon TCG iOS app. Owns:

- Source-agnostic domain models (`Card`, `CardSet`, `Series`, `CardOwnership`)
- Pluggable upstream sources behind a single `CardDataSource` protocol
  (TCGDex REST + Malie static-JSON CDN)
- GRDB-backed persistence with versioned migrations
- A `SyncOrchestrator` that coordinates fetch → persist with a delta strategy
- A `CloudSyncProvider` protocol stub (no-op shipped today)

No UIKit. No SwiftUI. No Combine. iOS 17+. Swift 5.9+. One third-party dependency: GRDB.

## Why this package

The app's data layer was tangled with UI code, which made parsing bugs frequent
and hard to test in isolation. Lifting the data layer into a standalone package:

- Forces the boundary between domain types (source-agnostic) and DTOs (mapper-internal)
- Makes every parser exhaustively testable against real upstream fixtures
- Lets new sources be added without touching existing code
- Persists localised fields per-language so any language can be rendered offline

## Install

Add as a local or remote SPM package:

```swift
.package(path: "../PokeTrainerLabData")
```

then list `PokeTrainerLabData` as a target dependency.

## Quick start — fetch → persist → query

```swift
import Foundation
import PokeTrainerLabData

// 1. Open or create the local store. Tests can use `.inMemory()` instead.
let storeURL = FileManager.default
    .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    .appendingPathComponent("poketrainerlab.sqlite")
let database = try AppDatabase.onDisk(at: storeURL)

// 2. Wire a data source. TCGDexCardDataSource is the default REST client.
let dataSource = TCGDexCardDataSource()

// 3. Sync the catalogue for the languages your app supports.
let orchestrator = SyncOrchestrator(dataSource: dataSource, database: database)
let result = await orchestrator.syncCatalog(
    languages: [.english, CardLanguage(identifier: "it")]
)
print("Upserted \(result.cardsUpserted) cards across \(result.setsUpserted) sets")

// 4. Query — works offline, returns domain types.
let cards = try await database.cardRepository.cards(setCode: "sv10")
for card in cards.prefix(3) {
    print(card.name(in: CardLanguage(identifier: "it")), "-", card.competitive.deckLimitID)
}

// 5. Record an ownership change.
try await database.cardOwnershipRepository.upsert([
    CardOwnership(variantID: "sv10-1", regularCount: 2, foilCount: 1)
])
```

## Architecture

```
PokeTrainerLabData/
├── Sources/PokeTrainerLabData/
│   ├── Models/             Source-agnostic domain types
│   ├── DataSources/
│   │   ├── Protocols/      CardDataSource + HTTP client boundary
│   │   ├── TCGDex/         REST client + DTOs + defensive mapper
│   │   └── Malie/          CDN client + DTOs + defensive mapper
│   ├── Persistence/        GRDB AppDatabase + records + repositories
│   ├── Sync/               SyncOrchestrator + SyncResult + delta strategy
│   └── CloudSync/          Protocol stub + no-op default
└── Tests/PokeTrainerLabDataTests/
    ├── Fixtures/           Real upstream JSON snapshots
    ├── Mappers/            TCGDex + Malie mapper tests
    ├── Persistence/        Repository round-trip tests (in-memory GRDB)
    └── Sync/               Orchestrator tests with mock data source
```

### Domain modelling rules

- Domain types are `Sendable`, value-only, and Codable.
- Cards and sets carry a `localizations: [CardLanguage: ...]` map. **English is
  always present** — competitive logic can read it unconditionally.
- Competitive identity (`deckLimitID`, `functionalCardID`, `regulationMark`,
  `legality`) is derived from canonical English data and never depends on the
  display language.
- Persistence types (`SeriesRecord`, `CardRecord`, etc.) are internal. Repositories
  return domain types only.

### Adding a new data source

Implement `CardDataSource`:

```swift
public actor MyCardDataSource: CardDataSource {
    public let providerID: CardSourceProvider = /* add a new case */
    public func fetchSeries(languages: [CardLanguage]) async throws -> [Series] { … }
    public func fetchSets(languages: [CardLanguage]) async throws -> [CardSet] { … }
    public func fetchCards(setCode: String, languages: [CardLanguage]) async throws -> [Card] { … }
}
```

No existing source or consumer needs to change. The orchestrator and the
persistence layer are source-agnostic.

### Mapper rules

Every mapper follows the same defensive pattern:

- No force-unwraps. Missing fields produce `nil`/empty values, never traps.
- Unknown enum values fall back to `.unknown` — the raw string is preserved on
  display-only fields (e.g. `categoryDisplay`).
- IDs are deterministic — same input always produces the same `variantID` /
  `deckLimitID` so sync runs are idempotent.

### Delta strategy

Default `HashEqualityDeltaStrategy` skips persistence when the freshly-fetched
entity is structurally identical to the stored one (all domain types are
`Hashable`). Apps that want looser semantics (e.g. ignore image-URL churn) can
implement `SyncDeltaStrategy` and pass it to `SyncOrchestrator.init`.

### CloudSync

`CloudSyncProvider` exists today only as a protocol + `NoOpCloudSyncProvider`.
When the real iCloud implementation lands it will conform without any package
API change — apps can ship the no-op stub safely until then.

## Testing

```bash
swift test
```

- Mapper tests run against real upstream JSON snapshots in `Tests/Fixtures/`.
- Repository tests use `AppDatabase.inMemory()` — no disk I/O, no network.
- Sync tests use a mock `CardDataSource` — no network in tests, ever.

## Constraints (intentional)

- No UIKit/SwiftUI/Combine imports anywhere. Any future image rendering or UI
  concerns must live outside this package.
- GRDB is the only third-party dependency. Do not add another without a strong
  reason and a documented migration path.
- All public async APIs use `async/await` and `Sendable`. No completion handlers.
- All errors thrown by data sources funnel through `CardDataSourceError` so
  callers handle them uniformly.

## Roadmap (out of scope today)

- Real `CloudSyncProvider` implementation backed by CloudKit
- Image asset cache (lives in the app, not here, because UIKit is required)
- Background sync scheduling (the app owns lifecycle decisions)
