# Data Flow — Poké TrainerLab

## Startup sequence

```
1. PokeTrainerLabApp.init
   └── AppDependencyContainer(.remoteCached)
         ├── Initializes all file stores (try? → in-memory fallback on failure)
         └── Creates repositories and use case factories

2. RootView.body renders TabView
   └── Collection tab selected by default
         └── CollectionView.task fires
```

## Set index loading

```
CollectionViewModel.loadSets()
  └── cardSetRepository.sets(language: .italian)
        └── MalieRemoteSetIndexLoader
              ├── FileMalieCacheStore.data(for: .setIndex)   ← cache hit?
              │     yes → decode + return
              │     no  →
              └── MalieHTTPClient.data(from: setIndexURL)
                    ├── success → FileMalieCacheStore.save(data, for: .setIndex)
                    │             decode + return
                    └── failure → FileMalieCacheStore.data(for: .setIndex) (stale fallback)
                                  or rethrow if no cache
```

## Expansion metadata preload (background)

Runs concurrently while the user browses the set list. Uses `maxConcurrentLoads = 4` to bound parallelism.

```
CollectionViewModel (after set list loads)
  └── PreloadExpansionMetadataUseCase.execute(sets:)
        └── withTaskGroup — processes up to 4 sets concurrently
              └── ResolveExpansionMetadataUseCase.execute(set:)
                    ├── FileExpansionMetadataCacheStore.metadata(for: setID)
                    │     valid hash? → return cached ExpansionComputedMetadata
                    │     stale/missing →
                    └── cardRepository.cards(set:)  ← triggers expansion JSON load (below)
                          └── BuildExpansionMetadataUseCase.execute(cards:)
                                └── FileExpansionMetadataCacheStore.save(metadata, for: setID)
```

Progress is reported back to `CollectionViewModel` via `AsyncStream` / task notifications. The UI shows a progress indicator and continues to be usable throughout.

## Expansion card loading (on-demand)

Triggered when the user opens a specific expansion (or during background preload above).

```
cardRepository.cards(set:)
  └── MalieRemoteCardRepository.cards(set:)        ← actor
        ├── loadedCardsByID contains set? → return cached [PokemonCard]
        └── MalieRemoteExpansionLoader.load(set:)
              ├── FileMalieCacheStore.data(for: .expansion(set))  ← cache hit?
              │     yes → decode MalieCardDTO array → MalieCardMapper → [PokemonCard]
              │     no  →
              └── MalieHTTPClient.data(from: expansionURL)
                    ├── success → FileMalieCacheStore.save(data, ...) → decode → map → cache in loadedCardsByID
                    └── failure → FileMalieCacheStore stale fallback → decode → map
                                  or rethrow (partial data accepted)
```

Loaded cards are kept in `MalieRemoteCardRepository.loadedCardsByID` (in-memory) for the session lifetime. This means the second request for the same set is O(1).

## Card ownership read path

```
ExpansionViewModel.loadCards()
  └── cardOwnershipRepository.ownerships()
        └── FileCardOwnershipRepository            ← actor; reads from Caches/ownership_v1.json
              └── [CardOwnership]
  └── BuildCardCollectionSlotOwnershipSummaryUseCase (per slot)
        └── CardCollectionSlotOwnershipSummary injected into CollectionSlotThumbnailView
```

## Card ownership write path

```
User taps +/- on CardDetailView
  └── CardDetailViewModel.increment/decrement(variantID:)
        └── UpdateCardOwnershipUseCase.execute(variantID:delta:repository:)
              ├── cardOwnershipRepository.ownership(variantID:) → current count
              ├── clamp to 0 if decrement would go negative
              └── cardOwnershipRepository.save(CardOwnership(variantID:copies:))
                    └── FileCardOwnershipRepository.save(_:)    ← actor
                          ├── load current ownerships from disk
                          ├── upsert/remove (copies == 0 → delete)
                          └── atomic write to Caches/ownership_v1.json
```

## Deck import path

```
User pastes decklist text
  └── DeckImportViewModel.importDeck(text:)
        ├── ParseDeckImportUseCase.execute(text:)
        │     → [DeckImportLine] + [ignoredLines]
        ├── ResolveDeckImportLinesUseCase.execute(lines:cards:)
        │     → DeckImportResolutionResult (resolved + unresolved lines)
        └── BuildDeckFromResolvedImportUseCase.execute(resolution:name:)
              └── Deck
                    └── DeckRepository.save(deck)
                          └── FileDeckRepository.save(_:)   ← actor
                                └── atomic write to Caches/decks_v1.json
```

## Deck detail load path

```
DeckDetailView.task
  └── DeckDetailViewModel.load()
        ├── cardRepository.cards()          ← all loaded sets (may trigger expansion loads)
        ├── ValidateDeckUseCase.execute(deck:cards:format:)
        │     → [DeckValidationIssue]
        └── AnalyzeDeckGapUseCase.execute(deck:cards:ownerships:)
              → DeckGapAnalysis
```

## Search path

```
SearchView.task
  └── SearchViewModel.buildIndex()
        └── cardRepository.cards()          ← all cards from all loaded sets
              └── BuildCardSearchIndexUseCase.execute(cards:)
                    → [CardSearchIndex] stored in SearchViewModel

User types query
  └── SearchViewModel.$searchText debounce
        └── FilterCardsUseCase.execute(filter:index:)
              → [PokemonCard] displayed in SearchView
```

## Cache invalidation

| Cache | Invalidation trigger |
|---|---|
| `FileMalieCacheStore` (Malie JSON) | Never (permanent; remote data is immutable per set hash) |
| `FileExpansionMetadataCacheStore` | Stale if `ExpansionComputedMetadata.hash` ≠ `CardSet.hash` |
| `MalieRemoteCardRepository` (in-memory) | App restart only |
| `FileDeckRepository` | Explicit save/delete operations |
| `FileCardOwnershipRepository` | Explicit save operations |

## Error handling policy

- **Network errors**: fall back to `FileMalieCacheStore` stale data; rethrow only if no cache available
- **File store init failure** (`try?`): fall back to in-memory implementation; failure is silent (no log)
- **Decode errors**: rethrow; callers display error state in UI
- **Partial preload failure**: `PreloadExpansionMetadataUseCase` collects per-set failures in `ExpansionMetadataPreloadFailure`; remaining sets continue loading

## Threading model

| Component | Isolation |
|---|---|
| `FileDeckRepository` | `actor` — serializes all disk access |
| `FileCardOwnershipRepository` | `actor` |
| `FileMalieCacheStore` | `actor` |
| `MalieRemoteCardRepository` | `actor` — serializes in-memory cache access |
| ViewModels | `@MainActor` — all UI updates on main thread |
| Use cases | Non-isolated; called from async contexts, safe for value types |
| `FileExpansionMetadataCacheStore` | Non-isolated (sync throws); called from `Task` wrappers |
