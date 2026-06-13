# PokeTrainerLab Code Audit

Generated 2026-06-13. Scope: ~14,134 LOC, 237 Swift files across one app target (`PokeTrainerLab`) and one test target (`PokeTrainerLabTests`). `Dead/`, `Pods/`, `.build/` excluded (none present). iOS deployment target: 17.

Findings cite `path/to/file.swift:LINE` so you can jump straight to them in Xcode. Each item has a recommended action; no code changes were made during this audit.

---

## 1. Executive summary

Top items to address, in priority order:

1. **[Critical] MalieRemoteCardSetRepository missing `setsBySeries` conformance** — §5.1 — `Data/Malie/Remote/MalieRemoteCardSetRepository.swift:3`. Build fails with a compiler error in any configuration using the remote stack; the app cannot ship without this fix.
2. **[High] JSON serialization errors silently produce `{}` card data** — §5.2 — `Data/Database/InitialSyncUseCase.swift:194–196`. Cards synced while any value in their JSON dict is non-serializable are stored permanently with an empty JSON payload, causing invisible data loss.
3. **[High] DB errors swallowed with `try?` in deck-card lookup** — §5.3 — `Domain/UseCases/ResolveDeckImportLinesUseCase.swift:35–43`. A failing DB query is indistinguishable from a "card not found" result, making it impossible to diagnose import failures.
4. **[Medium] `fatalError` in production static initializer** — §5.4 — `Data/Database/AppDatabase.swift:35`. If `makeEmpty()` ever fails the app crashes at startup with no recovery path.
5. **[Medium] `Task.detached(priority: .userInitiated)` for CPU-heavy index build** — §3.2 — `Features/Search/SearchViewModel.swift:61`. Detached task cannot be cancelled via the enclosing `Task`; uses `.userInitiated` priority for a potentially long-running build that should be `.utility`.
6. **[Medium] 9 ViewModels still using `ObservableObject`/`@Published`** — §4.1 — all `Features/**/*ViewModel.swift`. iOS 17 target allows migration to `@Observable`, which eliminates unnecessary redraws.
7. **[Medium] View-level `Task {}` closures capture `viewModel` strongly** — §8.1 — 8 call sites in `ExpansionView`, `DecksView`, `DeckImportView`, `DeckDetailView`, `CardDetailView`, `InitialSyncView`. If the view is dismissed while the task is running, the ViewModel is kept alive.
8. **[Low] Redundant `await` on synchronous `@MainActor` method** — §3.1 — `Features/Collection/CollectionViewModel.swift:104`. Emits a Swift compiler warning ("no async operations occur within 'await' expression").

---

## 2. Quick wins (≤30 min each)

- **Remove redundant `await`** — `Features/Collection/CollectionViewModel.swift:104`. Drop the `await` keyword from `await self?.upsertMetadata(metadata)` to clear the compiler warning; `upsertMetadata` is synchronous on the main actor.
- **Gate `print()` behind `#if DEBUG`** — `Features/InitialSync/InitialSyncViewModel.swift:44`. Replace with `logger?.error(...)` using the existing `AppLogger` injection pattern already present in other ViewModels.
- **Extract `CardLanguage(identifier: "it-IT")` to a static constant** — `Features/Collection/CollectionViewModel.swift:45`, `Features/InitialSync/InitialSyncViewModel.swift:31`. Name it once (e.g. `CardLanguage.appDefault`) and reference it everywhere to prevent typos and future inconsistency.
- **Add `setsBySeries` stub to `MalieRemoteCardSetRepository`** — `Data/Malie/Remote/MalieRemoteCardSetRepository.swift:12`. Implement the protocol requirement (even as a forwarding wrapper over `sets(language:)` with a synthetic top-level series) to unblock builds immediately while the GRDB path is the real implementation.

---

## 3. Concurrency

### 3.1 Redundant `await` on synchronous `@MainActor` method
- **Location:** `Features/Collection/CollectionViewModel.swift:104`
- **What:** The closure `{ [weak self] metadata in await self?.upsertMetadata(metadata) }` awaits a synchronous method; the compiler warns "no async operations occur within 'await' expression."
- **Why:** The spurious `await` adds a suspension point that doesn't exist, and the warning will become harder to distinguish from real concurrency issues as the codebase grows.
- **Action:** Remove the `await` keyword. The closure is already `@MainActor`-isolated through the enclosing `@MainActor` class; no actor hop is needed.
- **Severity:** Low

### 3.2 `Task.detached(priority: .userInitiated)` for a long-running index build
- **Location:** `Features/Search/SearchViewModel.swift:61–63`
- **What:** `BuildCardSearchIndexUseCase.execute(cards:)` runs inside `Task.detached(priority: .userInitiated)` and the result is immediately awaited via `.value`.
- **Why:** A detached task inherits no actor isolation and does not participate in cooperative task cancellation from the parent — if `load()` is cancelled externally, the index build continues until completion. `.userInitiated` is the highest user-facing priority and is appropriate for immediate UI response, not for a background catalog build that may touch thousands of cards.
- **Action:** Replace with `async let index = buildCardSearchIndexUseCase.execute(cards: cards)` (or a plain `await` call) to keep it in the structured-concurrency tree and let the parent task cancel it. If actor isolation must be broken for CPU throughput, use `.utility` priority.
- **Severity:** Medium

### 3.3 View-level `Task {}` closures capture ViewModel strongly
- **Location:** `Features/Collection/Expansion/ExpansionView.swift:101,111`, `Features/Decks/DecksView.swift:92`, `Features/Decks/DeckImport/DeckImportView.swift:99,109`, `Features/Decks/DeckDetail/DeckDetailView.swift:259`, `Features/CardDetail/CardDetailView.swift:237–238`, `Features/InitialSync/InitialSyncView.swift:118`
- **What:** Fire-and-forget `Task { await viewModel.someMethod() }` closures in SwiftUI button actions hold a strong reference to the ViewModel.
- **Why:** If the view is dismissed before the task completes, the ViewModel cannot be deallocated. In flows where ViewModels hold repository references or network sessions this extends resource lifetime unnecessarily.
- **Action:** Capture the ViewModel weakly: `Task { [weak viewModel] in await viewModel?.someMethod() }`. Alternatively, bind the Task lifetime to `.task {}` modifiers so SwiftUI cancels them on disappear.
- **Severity:** Medium

---

## 4. API modernity

### 4.1 Nine ViewModels using `ObservableObject` / `@Published` (iOS 17 target)
- **Location:** `Features/Home/HomeViewModel.swift:4`, `Features/Collection/CollectionViewModel.swift:16`, `Features/Collection/Expansion/ExpansionViewModel.swift:4`, `Features/Search/SearchViewModel.swift:4`, `Features/Decks/DecksViewModel.swift:4`, `Features/Decks/DeckImport/DeckImportViewModel.swift:4`, `Features/Decks/DeckDetail/DeckDetailViewModel.swift:4`, `Features/CardDetail/CardDetailViewModel.swift:4`, `Features/InitialSync/InitialSyncViewModel.swift:4`
- **What:** All nine ViewModels conform to `ObservableObject` and publish state via `@Published`; the iOS 17 deployment target supports the `@Observable` macro.
- **Why:** `ObservableObject` invalidates entire views on any `@Published` change; `@Observable` invalidates only views that read the specific property that changed, reducing unnecessary redraws at scale.
- **Action:** Migrate one ViewModel at a time using the `@Observable` macro. Replace `@StateObject` with `@State`, `@ObservedObject` with `@Bindable` or direct access, and remove `@Published` wrappers. Keep `@MainActor` annotations — they are orthogonal to `@Observable`.
- **Severity:** Medium

---

## 5. Bugs / logic errors

### 5.1 `MalieRemoteCardSetRepository` missing `setsBySeries` protocol conformance
- **Location:** `Data/Malie/Remote/MalieRemoteCardSetRepository.swift:3–13`
- **What:** `CardSetRepository` declares `setsBySeries(language:) async throws -> [(Series, [CardSet])]`; `MalieRemoteCardSetRepository` does not implement it, producing a compiler error.
- **Why:** The app does not build in any configuration that reaches this class (`AppEnvironment.remoteCached`). This is a blocking Critical — the build cannot succeed without a fix.
- **Action:** Add a `setsBySeries` implementation. For the remote stack it is acceptable to return a single synthetic series wrapping all sets from `sets(language:)` until the Malie API exposes series metadata directly.
- **Severity:** Critical

### 5.2 `try?` on JSON serialization silently stores empty card data
- **Location:** `Data/Database/InitialSyncUseCase.swift:194–196`
- **What:** `(try? JSONSerialization.data(withJSONObject: dict)) ?? Data()` discards serialization errors; cards whose JSON dict contains non-serializable values are stored with `cardDataJSON = "{}"`.
- **Why:** Once written, the empty JSON is treated as valid card data throughout the app. Features that decode `cardDataJSON` for variant details, foil info, or TCGL IDs will silently receive empty results — a permanent, invisible data quality defect that survives across app launches.
- **Action:** Propagate the error by removing `try?`; let it bubble up to the enclosing `try await database.dbWriter.write` call so the batch write fails and the failure is logged with `logger?.error(...)`.
- **Severity:** High

### 5.3 `try?` swallows DB errors in deck-card resolution
- **Location:** `Domain/UseCases/ResolveDeckImportLinesUseCase.swift:35–43`
- **What:** Both `cards(matchingName:language:)` and `cards(matchingDeckLimitID:language:)` are called with `try?`, turning any DB error into a `nil` (card-not-found) result.
- **Why:** A transient DB lock, migration error, or schema mismatch produces the same user-visible outcome as a genuinely missing card ("card not found" issue in `DeckImportResolutionResult`). There is no way to distinguish a data error from an expected miss.
- **Action:** Replace `try?` with `try` and propagate errors upward into `execute(lines:repository:language:)` as a thrown error, or log and track them as a distinct `DeckImportResolutionIssue` case (e.g., `.repositoryError`).
- **Severity:** High

### 5.4 `fatalError` in production static initializer
- **Location:** `Data/Database/AppDatabase.swift:33–38`
- **What:** `AppDatabase.empty` is a `static let` that calls `fatalError` if `makeEmpty()` throws.
- **Why:** Although `makeEmpty()` creates an in-memory `DatabaseQueue` (unlikely to fail in practice), placing a `fatalError` in a `static let` means any initialization failure terminates the process immediately with no error recovery or user-facing message. This also prevents unit tests from asserting on the failure path.
- **Action:** Replace the `static let` with a `static func makeEmpty() throws -> AppDatabase` call at the use site, or convert `AppDatabase.empty` to a `static var` protected by a throwing initializer that the caller handles.
- **Severity:** Medium

---

## 6. Security

_No findings._ No hardcoded API keys, Bearer tokens, or credentials were found in the source tree. No user-sensitive data is logged. Auth-token storage is not applicable (no user authentication in scope). The `eraseDatabaseOnSchemaChange = true` flag is correctly guarded by `#if DEBUG` at `Data/Database/AppDatabase.swift:43`.

---

## 7. Performance

### 7.1 `CollectionSetSummary` fully rebuilt on every metadata upsert
- **Location:** `Features/Collection/CollectionViewModel.swift:119–120`
- **What:** `upsertMetadata(_:)` calls `makeGroupedSummaries(from: seriesWithSets)` then `applyFilters()`, rebuilding and re-sorting the full grouped structure every time one metadata record arrives.
- **Why:** During progressive preload (§ `PreloadExpansionMetadataUseCase`), this fires for every set resolved — potentially dozens of times in quick succession. Each call maps, sorts, and filters the entire series/set tree, causing O(sets) main-actor work per callback.
- **Action:** Update only the single affected `CollectionSetSummary` in `groupedSummaries` rather than rebuilding the whole structure; call `applyFilters()` once with a debounce or coalescing mechanism (e.g., set a dirty flag and coalesce updates via a short `Task.sleep` or `AsyncStream`).
- **Severity:** Medium

### 7.2 `Task.detached(.userInitiated)` stifles system scheduling for index build
- **Location:** `Features/Search/SearchViewModel.swift:61–63`
- **What:** The card search index build is scheduled at `.userInitiated` priority in a detached task (see also §3.2).
- **Why:** `.userInitiated` competes with UI rendering. A large catalog (thousands of cards) may cause frame drops if the index build occupies a high-priority thread while SwiftUI is laying out.
- **Action:** Use `.utility` or `.background` priority if the index build takes more than a few milliseconds. Measure with Instruments before changing — if cards load fast enough the priority is irrelevant.
- **Severity:** Low

---

## 8. SwiftUI / UI

### 8.1 View-level fire-and-forget `Task {}` without `[weak viewModel]`
- **Location:** `Features/Collection/Expansion/ExpansionView.swift:101,111`, `Features/Decks/DecksView.swift:92`, `Features/Decks/DeckImport/DeckImportView.swift:99,109`, `Features/Decks/DeckDetail/DeckDetailView.swift:259`, `Features/CardDetail/CardDetailView.swift:237–238`, `Features/InitialSync/InitialSyncView.swift:118`
- **What:** Button and gesture handlers create `Task { await viewModel.method() }` without a weak capture. (See also §3.3 for the concurrency framing.)
- **Why:** SwiftUI `@StateObject`/`@ObservedObject` ViewModels are meant to have a controlled lifetime tied to their owning view. A strong capture inside an ongoing Task extends that lifetime past view dismissal.
- **Action:** Use `Task { [weak viewModel] in await viewModel?.method() }` for button actions, or attach the Task to the view lifecycle via `.task {}` modifier so SwiftUI cancels it automatically.
- **Severity:** Medium

### 8.2 `totalSetsCount` / `filteredSetsCount` recomputed via `flatMap` on every access
- **Location:** `Features/Collection/CollectionViewModel.swift:85–91`
- **What:** Both computed properties call `.flatMap(\.1).count` on the `groupedSummaries` / `filteredGroupedSummaries` arrays without caching.
- **Why:** These properties are read in `summaryText` (inside the view's `body`), so they execute on every render pass. The cost is proportional to the number of series × sets and is wasted when nothing has changed.
- **Action:** Convert to stored properties updated in `applyFilters()` alongside `filteredGroupedSummaries`.
- **Severity:** Low

---

## 9. Dead code / duplication / refactor

### 9.1 Oversized files (>300 LOC)
- **`Features/CardDetail/CardDetailView.swift:508`** — Extract ownership variant rows into a dedicated `CardVariantOwnershipRow` subview file; extract card image header into `CardDetailHeaderView`. Target: ≤250 LOC each fragment.
- **`Data/Mappers/MalieCardMapper.swift:415`** — Split per-field mapping logic (foil, energy, attack, weakness) into focused private helpers or a `MalieCardMapper+Energy.swift` extension. Severity: Medium.
- **`Features/Collection/Expansion/ExpansionViewModel.swift:364`** — Extract ownership aggregation logic into a dedicated use case. Severity: Medium.
- **`Domain/UseCases/BuildCardSearchIndexUseCase.swift:336`** — The tokenization and normalization logic is embedded inline; extract as a `CardSearchTokenizer` value type. Severity: Low.
- **`Features/Collection/Expansion/ExpansionView.swift:324`** — Extract filter sheet and card grid into sub-views. Severity: Low.
- **Severity:** Medium (for CardDetailView and MalieCardMapper), Low (for the rest)

### 9.2 Hardcoded `"it-IT"` language identifier at multiple call sites
- **Locations:** `Features/Collection/CollectionViewModel.swift:45`, `Features/InitialSync/InitialSyncViewModel.swift:31`
- **What:** The app's primary language is hard-coded as a string literal in two separate ViewModel inits.
- **Why:** A future locale change or multi-language support requires tracking down every usage manually; a typo produces a silent wrong-language lookup.
- **Action:** Define `static let appDefault = CardLanguage(identifier: "it-IT")` on `CardLanguage` and reference it everywhere.
- **Severity:** Low

### 9.3 `print()` not gated by `#if DEBUG`
- **Location:** `Features/InitialSync/InitialSyncViewModel.swift:44`
- **What:** `print("[InitialSync] Fatal error: \(error)")` is unconditional in a production code path.
- **Why:** All other ViewModels use the injected `AppLogger` protocol; this call bypasses the logging infrastructure and leaks potentially sensitive error details to the device console in release builds.
- **Action:** Replace with `logger?.error("InitialSync fatal error: \(error)")` and inject `AppLogger` into `InitialSyncViewModel` via its `init`, matching the pattern used in `CollectionViewModel` and `SearchViewModel`.
- **Severity:** Low

### 9.4 `MalieRemoteCardSetRepository` is isolated from the new domain protocol
- **Location:** `Data/Malie/Remote/MalieRemoteCardSetRepository.swift:3–13`
- **What:** Beyond the missing `setsBySeries` conformance (§5.1), this class uses a `MalieRemoteSetIndexLoader` directly and has no integration with the `Series` domain model.
- **Why:** The `.remoteCached` environment is currently non-functional and architecturally disconnected from the grouping abstraction used by `GRDBCardSetRepository`.
- **Action:** Once §5.1 is resolved, consider whether `MalieRemoteCardSetRepository` should remain as a standalone remote stack or be retired in favour of the local GRDB cache seeded by `InitialSyncUseCase`.
- **Severity:** Medium

---

## 10. Cross-cutting recommendations

1. **Establish an explicit error-propagation policy in the Data layer.** Three separate findings (§5.2, §5.3, §5.4) share the same root cause: errors are suppressed with `try?` or `fatalError` instead of being surfaced. Adopt a convention: Data layer methods always throw; Use Cases catch and translate errors into domain `Result` types or structured failure enums; ViewModels log and map to user-facing strings. This prevents silent data loss and makes error flows testable.

2. **Migrate ViewModels to `@Observable` in a single sprint.** The nine `ObservableObject` ViewModels (§4.1) are structurally identical — all are `@MainActor final class`, all use `@Published` — making migration mechanical. Doing it piecemeal risks mixed patterns. Execute all nine in one branch: remove `ObservableObject`, add `@Observable`, replace `@StateObject`/`@ObservedObject` with `@State`/direct access. The compiler will surface every required change.

3. **Adopt structured concurrency consistently.** Two separate findings (§3.2, §3.3) involve unstructured `Task` creation (detached or fire-and-forget) that breaks SwiftUI's lifetime management and cooperative cancellation. Establish a project-wide rule: `Task.detached` is used only when actor isolation must be deliberately broken for CPU throughput; all other async work uses `.task {}` modifiers or `async let`. This makes cancellation automatic and removes the need for manual `[weak self]` capture audits.

4. **Replace `print()` with the existing `AppLogger` injection everywhere.** A single `print()` was found in production code (§9.3), but the pattern of ad-hoc console logging is a risk as the codebase grows. Since `AppLogger` is already injectable across most ViewModels, the convention is established — enforce it via a custom SwiftLint rule (`custom_rules: no_bare_print`) to prevent regressions.

---

## 11. What was NOT audited

- **GRDB internals.** `DatabasePool`, `DatabaseQueue`, and migration logic were read for context but not deeply audited for correctness of index definitions, WAL configuration, or write-ahead log checkpointing.
- **Algorithmic correctness of `BuildCardSearchIndexUseCase`.** The tokenization and search strategy were scanned but not evaluated for correctness against the Pokemon TCG card naming conventions.
- **Test coverage depth.** `Tests/PokeTrainerLabTests/` was not reviewed for coverage gaps, flaky tests, or test quality. A quick scan confirmed tests exist for the critical Domain and Data paths per `CLAUDE.md` guidelines.
- **Third-party SPM dependency internals.** GRDB 6.x is treated as a black box; only the call-site usage was assessed.
- **Build settings and Xcode project structure.** `project.yml` (xcodegen config) was not opened; signing, capabilities, and build phase ordering were not reviewed.
- **Localization and string catalogs.** Italian strings are hardcoded throughout `Features/`. No assessment of localization completeness or translation quality was made.
- **Instruments / profiling.** Performance findings (§7) are based on code reading only. No profiling traces were run; actual runtime behaviour may differ.
- **Metal / Core Image.** No Metal kernels are present in this project.
- **StoreKit / IAP.** No StoreKit integration is present.

---

## 12. Verification

Spot-check: open Xcode, use the `path:line` reference below to jump to the cited location and confirm the claim.

- **§5.1** — open `Data/Malie/Remote/MalieRemoteCardSetRepository.swift`, lines 3–13. The class declares conformance to `CardSetRepository` but contains only `sets(language:)`; `setsBySeries(language:)` is absent, causing a compiler error.
- **§5.2** — open `Data/Database/InitialSyncUseCase.swift`, lines 194–196. `(try? JSONSerialization.data(withJSONObject: dict)) ?? Data()` — the fallback `Data()` converts to `""`, so `String(data:encoding:) ?? "{}"` stores `"{}"` as the card's JSON payload.
- **§5.3** — open `Domain/UseCases/ResolveDeckImportLinesUseCase.swift`, lines 35–43. Both `try? await repository.cards(matchingName:...)` and `try? await repository.cards(matchingDeckLimitID:...)` return `nil` on both "not found" and DB errors, with no distinction between the two cases.
- **§5.4** — open `Data/Database/AppDatabase.swift`, lines 33–38. The `static let empty: AppDatabase` closure calls `fatalError(...)` if `makeEmpty()` throws; there is no catch or fallback.
- **§3.1** — open `Features/Collection/CollectionViewModel.swift`, line 104. The closure body is `await self?.upsertMetadata(metadata)`; `upsertMetadata` is declared `private func upsertMetadata(...)` at line 116 — it is synchronous (no `async` keyword).
- **§3.2** — open `Features/Search/SearchViewModel.swift`, lines 61–63. `Task.detached(priority: .userInitiated) { useCase.execute(cards: cards) }.value` — detached with no cancellation token; `.value` is awaited synchronously in the parent task.
- **§4.1** — open any of `Features/Home/HomeViewModel.swift:4`, `Features/Search/SearchViewModel.swift:4`, etc. Each reads `final class XxxViewModel: ObservableObject`.
- **§8.1** — open `Features/CardDetail/CardDetailView.swift`, lines 237–238: `Task { await viewModel.decrementOwnership(for: variant) }` and `Task { await viewModel.incrementOwnership(for: variant) }` — no `[weak viewModel]` capture list.

If any finding doesn't reproduce when you visit the line, file an issue and I'll re-investigate.
