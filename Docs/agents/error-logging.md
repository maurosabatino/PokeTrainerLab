# Error Handling & Logging

Read this when working on: error types, ViewModel error surfaces, logging.

## Data layer (repositories, use cases)

- All async operations `throw` typed errors.
- Named error enums per module: `InitialSyncError`, `GRDBCardRepositoryError`, `MalieRemoteError`, `FileDeckRepositoryError`, etc.
- `try?` is acceptable only for truly optional side effects (e.g., cache cleanup, non-critical file writes) — never for core data operations.
- Log every caught error via `logger.error(...)` before swallowing or rethrowing.

## ViewModels

- Catch errors in `do { ... } catch { errorMessage = ... }` and expose them as `var errorMessage: String?`.
- Never propagate raw `Error` types to SwiftUI views.
- Never call `fatalError` or `preconditionFailure` in production paths.
- Never use `print()` — see Logging section.

## Forbidden patterns

```swift
// Never do this
fatalError("Unexpected state")
try! decoder.decode(...)
let x = try? riskyOperation()  // only acceptable for side-effect ops
print("debug info")
```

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
// Constructor injection
struct MyUseCase {
    let logger: AppLogger?
    func execute() { logger?.info("done") }
}
```

SwiftLint enforces `no_bare_print` — `print()` in source files is a warning. Use `logger.debug()` for temporary diagnostics (remove before merging).
