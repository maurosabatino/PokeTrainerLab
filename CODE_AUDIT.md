# CODE_AUDIT.md — PokeTrainerLab iOS

**Date:** 2026-06-14  
**Auditor:** ios-code-audit skill (Claude Sonnet 4.6)  
**Scope:** 15,086 LOC across 254 Swift files — `App/`, `Domain/`, `Data/`, `Features/`, `DesignSystem/`, `Tests/`  
**Build baseline:** Clean build — zero compiler errors, zero compiler warnings. SwiftLint: 15 warnings (all low-severity style issues).  
**Methodology:** Static analysis via three parallel agents (concurrency, dead-code, bugs/security/perf) + SwiftUI expert pass + manual verification of every Critical/High claim before propagation.

---

## 1. Executive Summary

Seven findings deserve immediate attention. No Critical findings were confirmed after verification — one Agent-C Critical claim (search-by-wrong-field in `ResolveDeckImportLinesUseCase`) was read and dropped: the code is correct by design (see §12).

1. **[High] `ImagePrefetchCoordinator` missing class-level `@MainActor`** — §3.1 — `Data/ImageCache/ImagePrefetchCoordinator.swift:3-9`. The `progress` property is written via a `@MainActor func` but the class itself is not actor-isolated, leaving a Swift 6 concurrency gap.
2. **[Medium] Orphaned GRDB ownership migration** — §5.1 — `Data/Database/OwnershipMigrationUseCase.swift`. Migration writes ownership to the GRDB `cardOwnership` table but no repository reads from it; the runtime stack still reads from `FileCardOwnershipRepository`. Migrated data is silently discarded.
3. **[Medium] `FilterCardsUseCase` two-argument overload rebuilds search index on every call** — §7.1 — `Domain/UseCases/FilterCardsUseCase.swift:10-16`. Any caller that uses the 2-arg overload instead of the 3-arg (index-receiving) variant incurs a full O(n) index rebuild per filter operation.
4. **[Medium] `ImageDiskCache` has no eviction policy** — §7.2 — `Data/ImageCache/ImageDiskCache.swift`. The cache writes to `~/Library/Application Support/ImageCache/` indefinitely with no size cap, file-count limit, or LRU eviction. Grows unbounded across app versions.
5. **[Medium] Unknown Malie rule-block types silently mapped to `.unknown()`** — §5.2 — `Data/Mappers/MalieCardMapper.swift`. When Malie ships a new rule block category, cards silently lose their rule text with no log entry and no way to detect the gap.
6. **[Medium] Empty deck import produces a nameless empty deck without error** — §5.3 — `Domain/UseCases/ParseDeckImportUseCase.swift`. An import string containing only whitespace or unresolvable lines returns a `Deck` with zero cards and no failure signal; `DeckImportViewModel` creates it silently.
7. **[Medium] Two concurrent `.task` modifiers in `ExpansionView`** — §3.2 — `Features/Collection/Expansion/ExpansionView.swift:107-112`. `load()` and `refreshOwnership()` launch as independent lifecycle tasks with no ordering guarantee; `refreshOwnership()` may complete against an empty card set on first appearance.

---

## 2. Quick Wins

Changes that take under 30 minutes each and have zero behavioral risk.

### 2.1 Dead `localizedPlayableID()` method in MalieCardMapper
- **Location:** `Data/Mappers/MalieCardMapper.swift:107-120`
- **What:** A `private static func localizedPlayableID(from:)` method is defined but never called anywhere in the codebase.
- **Why:** Dead code increases maintenance surface; future readers may incorrectly assume it is required.
- **Action:** Delete the method and its doc comment.
- **Severity:** Low

### 2.2 Duplicate `DeckSection` display-name extension in two files
- **Location:** `Features/Decks/DeckDetail/DeckDetailView.swift:267-276`, `Features/Decks/DeckImport/DeckImportView.swift:232-241`
- **What:** Two `private extension DeckSection` blocks exist — one with `displayName`, one with `importDisplayName` — providing the same Italian strings (`"Pokémon"`, `"Trainer"`, `"Energia"`, `"Sconosciuto"`).
- **Why:** Both must be updated in sync on any localization change; one will inevitably diverge.
- **Action:** Move the display-name computed property into `Domain/Models/` on `DeckSection` itself (or a shared `L10n+Decks.swift` extension), then delete both `private extension` blocks.
- **Severity:** Low

### 2.3 Hardcoded Italian strings in accessibility labels
- **Location:** `Features/Collection/Expansion/ExpansionView.swift:69` (`"Seleziona carte"`), `ExpansionView.swift:76` (`"Opzioni vista"`), `Features/CardDetail/Components/CardDetailHeroView.swift:41,45` (`"Rimuovi dai preferiti"`, `"Apri carta a schermo intero"`)
- **What:** Accessibility labels are hardcoded Italian, bypassing the L10n system. VoiceOver will always speak Italian regardless of device language.
- **Why:** Breaks accessibility for non-Italian speakers; violates the project L10n policy.
- **Action:** Add keys to `L10n+Collection.swift` / `L10n+CardDetail.swift` and replace literals with `L10n.*` references.
- **Severity:** Low

### 2.4 SwiftLint `opening_brace` style violations
- **Location:** Multiple files — confirmed in `Data/Database/InitialSyncUseCase.swift`, `Data/Mappers/MalieCardMapper.swift`, `Features/Decks/DeckImport/DeckImportViewModel.swift`, `Features/Collection/Expansion/ExpansionViewModel.swift` (8 total sites from Step-2 warning list)
- **What:** Opening braces on computed properties and closures appear on a new line rather than the same line, triggering SwiftLint `opening_brace` warnings.
- **Why:** Consistency; `make lint` reports these as warnings.
- **Action:** Run `make format` — SwiftFormat corrects these automatically.
- **Severity:** Low

---

## 3. Concurrency

### 3.1 `ImagePrefetchCoordinator` missing class-level `@MainActor`
- **Location:** `Data/ImageCache/ImagePrefetchCoordinator.swift:3-9`
- **What:** The class is `@Observable final class ImagePrefetchCoordinator` with no actor isolation at class level. The single mutation path is `@MainActor func update(_:)`, but the stored property `progress` itself carries no isolation guarantee.
- **Why:** In Swift 6 strict concurrency mode this becomes a compile error: reads of `progress` from a non-isolated context are data races unless the class is `@MainActor`. Any future code that accesses `progress` outside `@MainActor` will silently introduce a race today, or fail to compile under Swift 6.
- **Action:** Add `@MainActor` at the class declaration: `@Observable @MainActor final class ImagePrefetchCoordinator`. Remove the redundant `@MainActor` from `func update(_:)`.
- **Severity:** High

### 3.2 Two concurrent `.task` modifiers with no ordering guarantee in `ExpansionView`
- **Location:** `Features/Collection/Expansion/ExpansionView.swift:107-112`
- **What:** The view applies two independent `.task` modifiers: one for `viewModel.load()` (fetches cards and builds ownership map) and one for `viewModel.refreshOwnership()` (queries live ownership). Both start simultaneously on view appearance.
- **Why:** `refreshOwnership()` may complete before `load()` and find an empty card set, leaving ownership badges stale until the next invalidation. The race is non-deterministic and harder to reproduce on fast devices.
- **Action:** Run `refreshOwnership()` inside the same `.task` as `load()`, after `await viewModel.load()` completes, or have `load()` trigger an ownership refresh internally as its final step.
- **Severity:** Medium

### 3.3 `Task.detached` in `SearchViewModel` — justified but undocumented
- **Location:** `Features/Search/SearchViewModel.swift:63`
- **What:** `Task.detached(priority: .utility) { ... }` is used to build the search index off the `@MainActor`.
- **Why:** The choice is correct — structured concurrency from `@MainActor` context inherits main-actor isolation and would block the UI thread. `Task.detached` intentionally escapes that isolation. However, the next reader may not realize this and replace it with a plain `Task {}`, reintroducing the UI block.
- **Action:** Add a one-line comment above the `Task.detached` call explaining why detachment is required (`// Must escape @MainActor to run index build on a background thread`).
- **Severity:** Low

---

## 4. API Modernity

### 4.1 `URL(string:)!` force-unwrap on static literal in `MalieEndpointBuilder`
- **Location:** `Data/Malie/Remote/MalieEndpointBuilder.swift:7`
- **What:** The default `baseURL` is constructed with `URL(string: "https://cdn.malie.io/...")!` — a force-unwrap on a known-good static string.
- **Why:** Force-unwrap on a compile-time-known URL is not a runtime risk, but the pattern is banned by project policy and will trigger SwiftLint `force_unwrap`. The Swift 5.9+ `#URL("...")` macro provides the same result with a compile-time guarantee.
- **Action:** Replace with `#URL("https://cdn.malie.io/file/malie-io/tcgl/export/")`.
- **Severity:** Low

---

## 5. Bugs / Logic Errors

### 5.1 Orphaned GRDB ownership migration — write path exists, read path does not
- **Location:** `Data/Database/OwnershipMigrationUseCase.swift:14-24`, `Data/Database/Records/CardOwnershipRecord.swift`
- **What:** `OwnershipMigrationUseCase.executeIfNeeded()` upserts `CardOwnershipRecord` rows into the GRDB `cardOwnership` table. No `GRDBCardOwnershipRepository` exists anywhere in the codebase. The runtime ownership stack (`AppDependencyContainer`) injects `FileCardOwnershipRepository` at every call site.
- **Why:** After migration runs (guarded by `ownershipMigrationCompleted_v1` in `UserDefaults`), the source `FileCardOwnershipRepository` remains the live data store. All ownership records upserted into GRDB are permanently orphaned. The migration is a silent no-op from the user's perspective and wastes a full GRDB write transaction on every fresh install.
- **Action:** Either (a) implement `GRDBCardOwnershipRepository`, switch `AppDependencyContainer` to inject it, and complete the migration path, or (b) remove `OwnershipMigrationUseCase`, the `cardOwnership` table from the GRDB migration, and `CardOwnershipRecord` entirely if GRDB-backed ownership is no longer the goal.
- **Severity:** Medium

### 5.2 Unknown Malie rule-block types silently mapped to `.unknown()`
- **Location:** `Data/Mappers/MalieCardMapper.swift` — the `ruleBlock(from:)` mapping function
- **What:** When a `MalieCardDTO` contains a rule block type not covered by the mapper's switch, it falls through to `.unknown(rule:)` with no log entry.
- **Why:** When Malie adds a new block type (a new mechanic for a future generation), cards silently lose their rule text in the app. There is no signal — no warning log, no skipped-card counter — to alert developers that a new block type needs handling.
- **Action:** Add a `logger?.warning("Unknown rule block type '\(type)' for card \(dto.id)")` call in the default/unknown branch. Consider incrementing a per-set `skippedRuleCount` and surfacing it in `InitialSyncResult`.
- **Severity:** Medium

### 5.3 Empty deck import creates an empty deck without user-visible error
- **Location:** `Domain/UseCases/ParseDeckImportUseCase.swift`, `Features/Decks/DeckImport/DeckImportViewModel.swift`
- **What:** If the import string is blank or every line fails to resolve, `ParseDeckImportUseCase` returns a `Deck` with zero `DeckCard` entries. `DeckImportViewModel` creates and saves this deck without presenting an error.
- **Why:** The user sees an empty deck appear in their list with no indication that the import failed. Tapping "import" on whitespace is indistinguishable from a successful import of an empty deck.
- **Action:** Add a guard in `DeckImportViewModel` (or as a post-condition in `ParseDeckImportUseCase`): if `deck.cards.isEmpty`, set `errorMessage` rather than saving. Separately, guard `quantity > 0` inside `ParseDeckImportUseCase` to reject lines like `"0 Pikachu"`.
- **Severity:** Medium

### 5.4 TOCTOU `fileExists` check before read in `FileCardOwnershipRepository`
- **Location:** `Data/Ownership/FileCardOwnershipRepository.swift:108`
- **What:** The actor checks `FileManager.default.fileExists(atPath:)` then immediately reads `Data(contentsOf:)`. Another process could delete or replace the file between the two calls.
- **Why:** Actor isolation serializes all callers within the same process, so the in-process race is eliminated. The only realistic threat is an external process (iTunes backup restore, Files app) touching the ownership file simultaneously — an extremely rare scenario.
- **Action:** Remove the `fileExists` guard and handle `Data(contentsOf:)` throwing `NSFileReadNoSuchFileError` with a `return [:]` fallback. This collapses two filesystem calls to one and eliminates the window entirely.
- **Severity:** Low

---

## 6. Security

_No findings._ The GRDB `cards(matchingName:)` query correctly applies `ESCAPE '\\'` to the LIKE predicate (`Data/Database/Repositories/GRDBCardRepository.swift:92-100`). No network request builds URLs from unvalidated user input. No credentials or tokens are stored in plaintext.

---

## 7. Performance

### 7.1 `FilterCardsUseCase` two-argument overload rebuilds search index on every call
- **Location:** `Domain/UseCases/FilterCardsUseCase.swift:10-16`
- **What:** The `execute(cards:filter:)` overload (2 arguments) calls `buildCardSearchIndexUseCase.execute(cards:)` on every invocation, rebuilding a full `[PokemonCard.ID: CardSearchIndex]` dictionary before filtering. For a 236-card expansion this is O(n) work per keystroke.
- **Why:** Hot-path callers (`ExpansionViewModel`, `SearchViewModel`) correctly use the 3-argument overload with a cached index. But the 2-argument overload remains public, and any future caller using the shorter signature silently incurs the rebuild cost. The overload is a footgun.
- **Action:** Either delete the 2-argument overload entirely, or annotate it with a deprecation warning directing callers to the 3-argument version. Add a `MARK: - USAGE` comment on the type explaining the expected lifecycle: build the index once in `load()`, pass it to every `execute(cards:index:filter:)` call.
- **Severity:** Medium

### 7.2 `ImageDiskCache` has no eviction policy
- **Location:** `Data/ImageCache/ImageDiskCache.swift`
- **What:** `ImageDiskCache` writes images keyed by SHA-256 hash of URL to `~/Library/Application Support/ImageCache/` and never removes them. `clearCache()` exists but is a manual, destructive operation exposed only in Debug settings.
- **Why:** A user who syncs all six languages across all sets will cache thousands of card images. The cache grows indefinitely across app updates — 1,500 cards × ~100 KB per image × 6 languages = ~900 MB. iOS may not evict `Application Support` data under storage pressure (unlike `Caches/`).
- **Action:** (a) Move the cache directory from `Application Support/ImageCache/` to `Caches/ImageCache/` so iOS can reclaim it under storage pressure, AND (b) implement a size-based trim that runs on `ImageDiskCache` init: if total directory size exceeds `maxBytes` (configurable, e.g. 500 MB), delete oldest-accessed files until under budget.
- **Severity:** Medium

### 7.3 `JSONDecoder` instantiated per-mapping call
- **Location:** `Data/Database/Repositories/GRDBCardRepository.swift` (via `PokemonCardRecordMapper`), `Data/Database/Repositories/GRDBCardSetRepository.swift`
- **What:** `JSONDecoder()` is constructed on every call to `PokemonCardRecordMapper.toDomain(record:)`. During a 236-card batch upsert this creates 236 decoder instances.
- **Why:** `JSONDecoder` initialization is cheap but non-trivial. At sync time (thousands of cards per language) this adds measurable allocation pressure. A shared `private static let decoder = JSONDecoder()` at the mapper level is free and eliminates the churn.
- **Action:** Add `private static let decoder = JSONDecoder()` to `PokemonCardRecordMapper` and replace all `JSONDecoder()` instantiation sites within the type.
- **Severity:** Low

---

## 8. SwiftUI / UI

### 8.1 CoreMotion updates at 60 fps with only a coarse deadzone in `CardDetailView`
- **Location:** `Features/CardDetail/CardDetailView.swift:431-447`
- **What:** `CMMotionManager` is configured at 60 fps (`motionUpdateInterval = 1/60`). A deadzone (`motionDeadzone = 0.3`) suppresses small changes, but the handler still fires 60 times per second and evaluates the deadzone condition on every call.
- **Why:** The motion handler runs continuously even when the card is not visibly tilting (e.g., device lying flat). On A-series chips this is low-cost individually, but it keeps the motion subsystem active indefinitely while the fullscreen sheet is presented, consuming battery unnecessarily.
- **Action:** Reduce the update interval to 30 fps (`1/30`) — imperceptible for a tilt effect. Confirm that `stopDeviceMotionUpdates()` is called reliably when the sheet is dismissed, not only when `isMotionActive` is true at dismiss time.
- **Severity:** Medium

### 8.2 Ad-hoc `Binding(get:set:)` closures recreated on every body evaluation in `SettingsView`
- **Location:** `Features/Settings/SettingsView.swift:80`, `144`, `168`
- **What:** Three `Binding(get: { ... }, set: { ... })` closures are constructed inline in `body`. SwiftUI recreates these on every render pass, triggering identity comparison overhead and potentially causing child `Picker` views to see a structurally new `Binding` even when the underlying value did not change.
- **Why:** A new `Binding` instance on every render can force child views to re-evaluate unnecessarily. For pickers in a form this is typically imperceptible, but it is an anti-pattern that compounds when forms grow.
- **Action:** Extract each binding as a `private var` computed property on the view struct (e.g., `private var competitiveFormatBinding: Binding<DeckFormat>`). SwiftUI caches view struct properties between renders; the binding captures `self` which is value-typed and trivially copied.
- **Severity:** Medium

### 8.3 `Picker("", ...)` — empty label string without `.labelsHidden()`
- **Location:** `Features/CardDetail/CardDetailView.swift:75`, `Features/Settings/SettingsView.swift:138`, `148`
- **What:** Three `Picker` declarations use an empty string `""` as their label. VoiceOver announces "blank" for these controls.
- **Why:** Users with VoiceOver have no context for what the picker selects. The correct SwiftUI pattern is `Picker(L10n.X.label, ...).labelsHidden()` — the label carries semantic meaning for accessibility but is hidden visually.
- **Action:** Replace `Picker("", ...)` with `Picker(L10n.CardDetail.tabPickerLabel, ...).labelsHidden()` and equivalents in SettingsView. Add the missing L10n keys.
- **Severity:** Low

### 8.4 Accessibility labels hardcoded in Italian — four button sites
- **Location:** `Features/Collection/Expansion/ExpansionView.swift:69,76`, `Features/CardDetail/Components/CardDetailHeroView.swift:41,45`
- **What:** `.accessibilityLabel("Seleziona carte")`, `"Opzioni vista"`, `"Rimuovi dai preferiti"`, `"Apri carta a schermo intero"` are hardcoded Italian. VoiceOver users on non-Italian locales always hear Italian labels.
- **Why:** Cross-referenced with §2.3. All four sites need L10n keys.
- **Action:** See §2.3.
- **Severity:** Low

---

## 9. Dead Code / Duplication / Refactor

### 9.1 `ExpansionViewModel` is 335 LOC with five distinct concerns
- **Location:** `Features/Collection/Expansion/ExpansionViewModel.swift`
- **What:** The file handles: (1) card loading, (2) live ownership loading and update fan-in, (3) search/filter application, (4) slot building and sorting, (5) selection mode and batch ownership operations, (6) expansion-level ownership summary computation.
- **Why:** Any change to filtering logic, selection behavior, or ownership display requires editing this single 335-line class. Concerns are interleaved, making unit testing individual behaviors difficult.
- **Action:** Extract ownership management into a dedicated `ExpansionOwnershipCoordinator` (injected `@Observable` helper) and selection state into `ExpansionSelectionState`. The public API surface of `ExpansionViewModel` does not need to change.
- **Severity:** Medium

### 9.2 `CardDetailFullscreenSheet` is 215+ LOC inline in `CardDetailView.swift`
- **Location:** `Features/CardDetail/CardDetailView.swift:268-482`
- **What:** `CardDetailFullscreenSheet` — the tilt-enabled fullscreen card view with CoreMotion integration — is defined in the same file as `CardDetailView`. The file requires `// swiftlint:disable file_length` to pass lint.
- **Why:** Two unrelated presentation layers (the slide-up detail sheet and the fullscreen tilt view) share a file, complicating navigation and review. The `file_length` suppression masks the structural problem.
- **Action:** Move `CardDetailFullscreenSheet` to `Features/CardDetail/Components/CardDetailFullscreenSheet.swift`. `CardTiltConfiguration` is already at file scope and can move with it. Remove the `// swiftlint:disable file_length` comment from `CardDetailView.swift`.
- **Severity:** Medium

### 9.3 Near-identical resolved / unresolved card row builders in `DeckImportView`
- **Location:** `Features/Decks/DeckImport/DeckImportView.swift` — `resolvedCardRow(_:)` and `unresolvedCardRow(_:)` builder methods
- **What:** The two private view builders share the same layout structure (HStack, leading image/placeholder, name label, count badge, trailing status icon) differing only in image source and trailing icon. Approximately 80% of the code is duplicated.
- **Why:** UI changes to the row layout (spacing, font, color) must be applied in both methods; one copy will eventually drift.
- **Action:** Extract a single `DeckImportCardRow` view with a `state: DeckImportRowState` enum parameter (`.resolved(card:count:)`, `.unresolved(name:count:)`). Both callers instantiate this view.
- **Severity:** Medium

### 9.4 `AppDependencyContainer.init` body is 82 lines — 2 over the SwiftLint limit
- **Location:** `App/AppDependencyContainer.swift`
- **What:** The initializer body is 82 lines, triggering a SwiftLint `function_body_length` warning (limit: 80).
- **Why:** Minor; no functional impact.
- **Action:** Extract GRDB construction and migration wiring into a `private static func makeDatabase() throws -> AppDatabase` helper, reducing the init body below 80 lines.
- **Severity:** Low

### 9.5 `MalieCardMapper` type body is 415 LOC — exceeds the 300-line threshold
- **Location:** `Data/Mappers/MalieCardMapper.swift`
- **What:** The mapper is a single `enum` namespace with 415 lines covering card mapping, foil detection, rule block parsing, tag normalization, and energy detail extraction.
- **Why:** New Malie data types require editing a large, dense file. Deleting the dead `localizedPlayableID()` (§2.1) reclaims ~15 lines but is insufficient alone.
- **Action:** Split into focused mappers: `MalieRuleBlockMapper`, `MalieFoilMapper`, `MalieTagNormalizer`. `MalieCardMapper.toDomain` delegates to them.
- **Severity:** Low

---

## 10. Cross-Cutting Recommendations

1. **Complete the ownership stack migration.** `OwnershipMigrationUseCase` (§5.1) implies a planned move to GRDB-backed ownership. Either build `GRDBCardOwnershipRepository` and complete the migration, or remove the migration and the `cardOwnership` table entirely. Leaving both paths in production is confusing and wastes write transactions on every fresh install.

2. **Move the image cache from `Application Support/` to `Caches/`.** `Application Support` is backed up by iCloud and is not reclaimed by iOS under storage pressure. Card image caches belong in `Caches/` where the OS can manage them. Pair this with an explicit size budget (§7.2) to avoid silent unbounded growth.

3. **Delete or deprecate the 2-argument `FilterCardsUseCase.execute` overload.** The safe, efficient path is the 3-argument (index-receiving) overload. The 2-argument overload is a footgun that rebuilds the index on every call (§7.1). Enforce the cache-first pattern at the type level by removing the dangerous shortcut.

4. **Finish localizing all remaining Italian UI strings.** The `no_hardcoded_strings` SwiftLint rule enforces this for `Text(...)` but not `.accessibilityLabel(...)`. Sort-mode labels (`CollectionSortMode.label`), section titles, and all accessibility labels still contain hardcoded Italian (§2.3, §8.3, §8.4).

5. **Log all silent data-loss paths.** Both `MalieCardMapper` (§5.2) and `PokemonCardRecordMapper` silently discard records on mapping failure with no log entry. Every `compactMap { try? ... }` on a data-critical path should become `compactMap { record in try? ... ?? { logger?.warning(...); return nil }() }`.

---

## 11. What Was NOT Audited

- **GRDB 6.x internals.** The library is treated as a black box. Query plan efficiency and SQLite pragma settings were not reviewed.
- **Instruments profiling / runtime measurements.** All performance findings (§7) are based on static analysis. Actual frame-time and memory impact were not measured.
- **Translation correctness.** The audit detects untranslated or hardcoded strings but does not assess wording quality or completeness for the five non-Italian languages in `Localizable.xcstrings`.
- **Test coverage depth.** The test targets were scanned for structure; individual test-case coverage was not assessed. The 102-test count is noted; coverage percentages were not computed.
- **Build settings and Xcode scheme configuration.** No review of signing, capabilities, entitlements, or compiler flag settings.
- **`Docs/` directory.** Obsidian product/architecture docs are excluded — not compiled, not in scope.
- **Metal / GPU code.** None present in this project.
- **Third-party dependency internals.** GRDB, Swift package dependencies treated as black boxes.

---

## 12. Verification

Every High finding was verified by reading the cited file and lines directly before inclusion in this report.

- **§3.1 — `ImagePrefetchCoordinator` missing `@MainActor`**  
  `Data/ImageCache/ImagePrefetchCoordinator.swift:3-9`.  
  Confirmed: `@Observable final class ImagePrefetchCoordinator` — no `@MainActor` at class level. `func update(_:)` at line 7 carries `@MainActor`; the stored `var progress: ImagePrefetchProgress?` at line 5 carries no actor isolation. The gap is real and would surface as a Swift 6 compile error under strict concurrency.

- **§3.2 — Two concurrent `.task` modifiers in `ExpansionView`**  
  `Features/Collection/Expansion/ExpansionView.swift:107-112`.  
  Confirmed: `.task { await viewModel.load() }` at line 107 and `.task { await viewModel.refreshOwnership() }` at line 110 — two independent modifiers with no sequencing between them.

- **§5.1 — Orphaned GRDB ownership migration**  
  `Data/Database/OwnershipMigrationUseCase.swift:14-24`.  
  Confirmed: `record.upsert(db)` writes to `cardOwnership`. Project-wide grep for `GRDBCardOwnershipRepository` returns zero results. `AppDependencyContainer` injects `FileCardOwnershipRepository` at every ownership call site. Migration data is permanently orphaned.

- **DROPPED — Agent C Critical: `ResolveDeckImportLinesUseCase` searching by wrong field**  
  `Domain/UseCases/ResolveDeckImportLinesUseCase.swift:42`.  
  Agent C claimed the code calls `cards(matchingDeckLimitID: line.name, ...)` instead of using a `deckLimitID` field. Reading the file confirms: in the deck import text format, the card name field IS the `deckLimitID` (canonical English name). The two-pass lookup (localized name first, then `deckLimitID` fallback) is correct by design. Finding DROPPED — not a bug.
