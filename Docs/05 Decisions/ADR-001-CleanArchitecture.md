# ADR-001 — Clean Architecture with constructor injection

**Date:** 2025  
**Status:** Accepted

---

## Context

The app needs to be testable without hitting the network, support a bundled (offline/mock) and a remote (Malie API) data environment, and remain maintainable as new features are added.

---

## Decision

Use Clean Architecture with three layers:

- **Domain** — pure Swift; no framework imports; only protocols, models, use cases
- **Data** — concrete implementations of Domain protocols; owns network, persistence, mappers
- **Features** — SwiftUI views and ViewModels; depends only on Domain protocols

Dependencies flow inward: `App → Features → Domain ← Data`.

`AppDependencyContainer` wires everything at startup. Features receive their dependencies through `init` (constructor injection). No singletons, no environment objects for data dependencies.

---

## Consequences

**Positive:**
- Domain use cases and models are 100% testable without mocking UIKit/SwiftUI
- Swapping `MockCardRepository` for `MalieRemoteCardRepository` requires one line change in `AppDependencyContainer`
- Features can evolve independently; adding a new tab requires no changes to Domain or Data

**Negative:**
- More boilerplate: every Feature screen carries its dependency list in `init`
- `AppDependencyContainer` becomes a large file as the app grows; will need to split into sub-containers per feature area

---

## Alternatives considered

- **SwiftUI `@EnvironmentObject`** — rejected; implicit dependencies, hard to test, tight coupling to view hierarchy
- **Singleton services** — rejected; untestable, shared mutable state
