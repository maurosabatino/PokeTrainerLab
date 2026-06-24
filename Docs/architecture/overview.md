# Architecture Overview

PokeTrainerLab is an iOS SwiftUI app organized around a clear domain layer, repository protocols, injected dependencies, and feature-owned SwiftUI screens.

## Current Shape

- SwiftUI app shell in `App/`.
- Feature screens in `Features/`.
- Reusable UI components and tokens in `DesignSystem/`.
- Pure business logic in `PokeTrainerLabDomain/`.
- Data sources, persistence, repository implementations, and sync infrastructure in `PokeTrainerLabData/`.
- App-only infrastructure in `Data/`.
- Generated Xcode project from `project.yml` through XcodeGen.

Dependency direction:

```text
App -> Features -> PokeTrainerLabDomain <- PokeTrainerLabData
```

Features depend on domain protocols and models. Data implementations satisfy those protocols. App-level composition wires concrete dependencies into ViewModels.

## SwiftUI And MVVM

SwiftUI Views should be lightweight renderers of ViewModel state. They should not contain business logic, persistence details, live dataset parsing, or hardcoded feature data.

ViewModels should be:

- `@Observable @MainActor final class`
- created through constructor injection
- responsible for screen state, loading, user actions, and error presentation
- backed by repository protocols or use cases

## Dependency Container

The app should compose dependencies in a container rather than using global singletons. This keeps previews, tests, and future backend/local implementations interchangeable.

Expected dependency flow:

- App container creates repositories, services, and loggers.
- Views receive ViewModels or factories from the app composition layer.
- ViewModels receive protocols, not concrete persistence/network types.

## Domain Model

Domain models represent Pokémon TCG concepts such as cards, sets, ownership, deck requirements, and card identity. They should be independent from SwiftUI, GRDB, network DTOs, and localized presentation concerns unless explicitly modeled.

Card identity must remain precise: a printed variant, a functional playable card, a deck-limit identity, and a localized display key are not always the same thing.

## Repository Protocols

Repository protocols define what the app needs from data sources. They belong with domain concepts and should avoid leaking GRDB, HTTP, file-system, or DTO details.

Use repository protocols for:

- card lookup and browsing
- set lookup
- ownership state
- deck requirements and deck lists
- search
- future sync and backend-backed data

## Mock Repositories

Every user-facing feature should be buildable with mock repositories. Mocks support previews, tests, and early frontend work before real persistence or datasets are complete.

Mocks should be deterministic and intentionally small. Put larger reusable fixtures in established mock data or test fixture locations.

## Persistence Direction

Local persistence is expected to support offline-first ownership and card data workflows. Persistence details should remain behind repository implementations.

Do not modify released migrations unless explicitly requested. If the project is using a documented DEBUG-only evolving migration strategy, follow that local rule and keep schema changes coordinated with tests.

## Dataset Direction

The app is expected to use a real local Pokémon TCG dataset over time. Dataset DTOs and mapping belong in the data layer. Domain models should remain stable and useful even when the upstream dataset changes shape.

## Future Sync And Backend

Future sync/backend work should preserve local-first behavior. Backend clients, sync orchestration, and conflict handling should remain behind services and repository implementations so UI and domain code do not depend on transport details.
