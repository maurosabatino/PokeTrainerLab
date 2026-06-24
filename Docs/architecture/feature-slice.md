# Feature Slice Pattern

Every feature should be implemented as a small vertical slice:

```text
Domain model -> Repository protocol -> Repository implementation -> ViewModel -> View -> Preview -> Tests
```

This sequence keeps the app understandable for humans and agents. It also keeps UI work unblocked by real persistence or backend work.

## 1. Domain Model

Define the core concept first. The model should describe the product idea without SwiftUI, persistence, networking, or DTO details.

Examples:

- card pool item
- owned card quantity
- deck requirement
- set summary
- search filter

## 2. Repository Protocol

Define how the feature reads or writes data. The protocol should express app needs, not storage mechanics.

Good protocols use domain types and async APIs where appropriate. Avoid exposing GRDB records, HTTP responses, or file paths unless the domain truly requires them.

## 3. Repository Implementation

Provide at least one implementation:

- mock implementation for previews and tests
- local implementation for persisted data
- dataset implementation for bundled or cached card data
- future remote/sync implementation when needed

For early frontend work, the mock implementation is enough if the protocol is realistic.

## 4. ViewModel

The ViewModel owns screen state and user actions.

Required conventions:

- `@Observable @MainActor final class`
- constructor-injected dependencies
- no singletons
- no direct persistence or network details
- `errorMessage: String?` when errors can be surfaced
- errors logged before being swallowed

## 5. View

The View renders ViewModel state. It should be small, declarative, and data-driven.

Rules:

- no hardcoded feature data in Views
- no business logic in Views
- no `AsyncImage`; use `CachedAsyncImage`
- no raw colors; use design tokens
- no `.onAppear { Task { } }`; use `.task { }`
- localized copy through `L10n.*`, `Text(verbatim:)`, or formatted values

## 6. Preview

Every feature screen should have a preview backed by mock data or a mock repository. Previews should exercise useful states:

- loaded
- empty
- error when practical
- large content when layout risk is high

## 7. Tests

Add the narrowest useful test for the slice.

Preferred test targets:

- domain/use-case tests for logic
- repository mapper tests for data transformation
- ViewModel tests for loading, state transitions, and actions

Avoid live network and real user data. Use in-memory persistence and deterministic fixtures.

## Done Criteria

- The feature can run with mock data.
- The View does not create or own domain data.
- The ViewModel depends on protocols.
- Preview compiles and demonstrates the intended state.
- At least one focused test covers the new behavior.
- `make lint` passes or any toolchain limitation is reported.
