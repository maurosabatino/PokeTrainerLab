# PokeTrainerLab Code Audit

**Date:** 2026-06-15
**Codebase size:** 17,527 LOC across 268 Swift files (excluding `Resources/`, `Docs/`, project artifacts)
**Targets:** iOS 17.0+
**SwiftLint baseline:** 19 violations / 0 serious; build: clean, but Swift 6 mode warnings present.

This audit is a snapshot. Numbered headings (`§N.M`) are stable references — cite them in follow-up tickets and PRs. If a finding is later removed, leave its number with a `_REMOVED:_` marker so external references don't break.

---

## 1. Executive summary

Highest-impact findings, in priority order. Each entry references the underlying finding (§N.M).

1. **[Critical] TCGDex cards use `variantID` as their `deckLimitID`** — §5.1 — `Data/Mappers/TCGDexCardMapper.swift:18` and `Data/Database/SetCardDownloadUseCase.swift:169`. Every TCGDex-sourced card stores a different `deckLimitID` per foil variant, so deck-copy-limit validation is broken for the entire TCGDex catalog.
2. **[High] Swift 6 strict-isolation errors in `CollectionViewModel`** — §3.1 — `Features/Collection/CollectionViewModel.swift:166-168` (and three sibling sites). Implicit `self` in a `for await` body inside a task-group closure. Currently warnings; hard build errors as soon as the project flips to Swift 6 mode.
3. **[High] Deprecated `FilterCardsUseCase.execute(cards:filter:)` rebuilds the search index per call** — §4.1 — `Features/Home/HomeViewModel.swift:108-117`. Eight invocations per `load()` rebuild an O(n) index eight times.
4. **[High] CMMotionManager callback mutates `@State` without explicit MainActor isolation** — §3.2 — `Features/CardDetail/Components/CardDetailFullscreenSheet.swift:183-192`. Works today by virtue of `.main` OperationQueue, but is a Swift 6 strict-isolation violation and a latent data-race hazard.
5. **[High] Hardcoded Italian strings throughout feature views** — §5.2 — at least 15 user-visible strings in `Features/Collection`, `Features/Decks`, `Features/CardDetail`, `Features/Home`. Bypasses the L10n pipeline that is otherwise enforced by SwiftLint.
6. **[High] Two oversized data-layer files** — §9.1 — `Data/Database/DynamicSetCatalogBuilder.swift` (473 lines) and `Data/Mappers/MalieCardMapper.swift` (424 lines / 365-line enum body). Already over the SwiftLint warning threshold; mixing concerns that should be split.
7. **[Medium] `preconditionFailure` on database init crashes the app in production** — §5.3 — `App/AppDependencyContainer.swift:56,84,114`. `preconditionFailure` is **not** stripped in release builds; if `AppDatabase.makeShared()` ever throws on a user's device (disk full, sandbox revoked, corruption), the app crashes instead of degrading.
8. **[Medium] Misleading code comment about `preconditionFailure`** — §5.4 — `Data/Extensions/URL+StaticString.swift:5`. Comment claims "preconditionFailure is stripped in release builds" — it is not. Risk of the wrong mental model propagating.
9. **[Medium] Per-summary recompute of `groupedSummaries`** — §7.1 — `Features/Collection/CollectionViewModel.swift:167`. Every ownership summary received from the task group triggers a full rebuild of all series/sets summaries. O(n²) in the worst case for a screen that already renders a long list.
10. **[Medium] Sequential `await isCached` per URL in image prefetch** — §7.2 — `Data/ImageCache/ImagePrefetchUseCase.swift:36-39`. For ~5000 cached URLs, this is 5000 sequential actor hops before the first download starts.

---

## 2. Quick wins

≤30-minute mechanical fixes — bundle into a single cleanup PR.

### 2.1 SwiftLint warnings still in the build
- **Location:** see SwiftLint output (19 warnings).
- **What:** Mix of `opening_brace`, `identifier_name` (`t` in `AppDatabase.swift:121`, `m` in `CardDetailFullscreenSheet.swift:19`), `function_parameter_count` (`DynamicSetCatalogBuilder.swift:195` 6 params; `TestPokemonCardFactory.swift:5` 7 params), `let`-vs-`var` (`DynamicSetCatalogBuilder.swift:434`), and `type_body_length` (`MalieCardMapper.swift:4`).
- **Why:** Codebase rule is `make lint` clean before merging — see `CLAUDE.md` Definition of Done.
- **Action:** Run `make format`, then resolve the residual lints individually.
- **Severity:** Low

### 2.2 `fatalError` in a SwiftUI preview
- **Location:** `Features/Settings/SettingsView.swift:256`
- **What:** `do { return try AppDatabase.makeEmpty() } catch { fatalError("Preview AppDatabase: \(error)") }`
- **Why:** Previews shouldn't crash; a single preview crash can take down the entire canvas.
- **Action:** Use an `EmptyView()` fallback with a `Text("Preview unavailable: \(error)")`.
- **Severity:** Low

### 2.3 Redundant `Task { @MainActor in ... }` from main-isolated callers
- **Location:** `App/PokeTrainerLabApp.swift:49-51`; `Features/Settings/UserProfileViewModel.swift:47-51`.
- **What:** Caller is already `@MainActor`-isolated; the inner `@MainActor` is a no-op that hides intent.
- **Why:** Misleading and inflates the apparent concurrency surface.
- **Action:** Drop `@MainActor` annotation from these `Task` closures (keep `[weak self]`).
- **Severity:** Low

### 2.4 Stale CLAUDE.md migration version
- **Location:** `CLAUDE.md` GRDB Schema section ("Current migration: v1") vs `Data/Database/AppDatabase.swift:120-124` (v2 exists).
- **What:** The docs claim only `v1` exists; `v2` was added (adds `source_provider` to `pokemonCard`).
- **Why:** A stale schema reference invites future developers to make incorrect migration assumptions.
- **Action:** Update `CLAUDE.md` to reflect v2 and add the `source_provider` column to the `pokemonCard` table doc.
- **Severity:** Low

### 2.5 `var result` should be `let`
- **Location:** `Data/Database/DynamicSetCatalogBuilder.swift:434`
- **What:** Compiler warning surfaced by SwiftLint.
- **Why:** Trivial cleanup.
- **Action:** Change `var result` to `let result`.
- **Severity:** Low

### 2.6 Inconsistent opening-brace formatting
- **Location:** 8 sites flagged by `opening_brace` — `MalieCardMapper.swift:151,162,310,324`; `FileCardOwnershipRepository.swift:117`; `ParseDeckImportUseCase.swift:51,61,68`; `CollectionView.swift:86`; `ExpansionView.swift:157`; `CollectionSetCardView.swift:67`; `CollectionSlotThumbnailView.swift:81`.
- **What:** Closing-brace-then-newline-then-`else` (or similar) pattern instead of K&R.
- **Why:** Inconsistency with the rest of the codebase.
- **Action:** Run `make format`; manually fix residual cases.
- **Severity:** Low

---

## 3. Concurrency

### 3.1 Swift 6 strict-isolation errors in `CollectionViewModel`
- **Location:** `Features/Collection/CollectionViewModel.swift:166-168` (5 compiler warnings clustered here)
- **What:** Inside the `for await (setID, summary) in group` body (inside `withTaskGroup`'s trailing closure), references to `ownershipBySetID`, `groupedSummaries`, `seriesWithSets`, and the `makeGroupedSummaries`/`applyFilters` calls do not use explicit `self.`. Compiler emits "is an error in the Swift 6 language mode."
- **Why:** Hard build break the moment the project enables Swift 6 mode. Even outside Swift 6, the implicit captures here are ambiguous — `[weak self]` is on the outer `Task` and an unwrapped `self` is introduced by `guard let self else { return }` at line 138, so the references work, but the compiler still wants the explicit form to make the capture path readable.
- **Action:** Prefix all three property accesses on lines 166-168 with `self.`. Audit the codebase for the same pattern (grep build logs for "implicit use of 'self'" once flipped to Swift 6).
- **Severity:** High

### 3.2 CMMotionManager callback writes `@State` without explicit MainActor isolation
- **Location:** `Features/CardDetail/Components/CardDetailFullscreenSheet.swift:183-192`
- **What:** `motionManager.startDeviceMotionUpdates(to: .main) { motion, _ in ...; tiltX = newX; tiltY = newY }` — the closure is not `@MainActor`-isolated, and mutates `@State` properties on the view.
- **Why:** Works today because `.main` is the main `OperationQueue`, so the closure naturally runs on the main thread. Under Swift 6 strict isolation this becomes a diagnostic because the closure type is non-isolated; also, a future change of dispatch queue would introduce a real data race silently.
- **Action:** Wrap mutations in `MainActor.assumeIsolated { ... }` or refactor motion handling into a dedicated `@MainActor @Observable` view model owned by the view. Same pattern applies if any other view passes a closure to a system framework with `.main` queue.
- **Severity:** High

### 3.3 `Task.detached` without lifecycle tracking
- **Location:** `Features/Search/SearchViewModel.swift:65-67`
- **What:** A `Task.detached(priority: .utility) { ... }.value` builds the search index but isn't stored or cancellable; if the search screen disappears mid-build, the work continues to completion.
- **Why:** Wastes CPU and battery; awaits resolve into a view model that may no longer exist.
- **Action:** Store as `@ObservationIgnored nonisolated(unsafe) private var indexTask: Task<..., Never>?`, cancel in `deinit` and at the top of `load()`. Better: prefer a structured `Task { }` and let SwiftUI `.task {}` cancellation cascade.
- **Severity:** Medium

### 3.4 `nonisolated(unsafe)` task properties are sound, but document the pattern
- **Location:** `Features/Collection/CollectionViewModel.swift:45-46` and similar in other view models.
- **What:** `@ObservationIgnored nonisolated(unsafe) var preloadTask: Task<Void, Never>?` is the canonical workaround for cancelling tasks from a non-actor-isolated `deinit`.
- **Why:** The pattern is correct, but the `unsafe` keyword can scare reviewers into "fixing" it incorrectly.
- **Action:** Add a one-line code comment at the first declaration explaining why this is the idiomatic Swift 5.10 / 6 pattern, then reference it from CLAUDE.md's concurrency rules table.
- **Severity:** Low

### 3.5 Sendable conformance missing on domain model structs
- **Location:** `Domain/Models/PokemonCard.swift`, `CardSet.swift`, `CardOwnership.swift`, `Series.swift`, `Deck.swift`, `CollectionSetSummary.swift`, ...
- **What:** Domain value types are not explicitly marked `Sendable`. They compose only value types today, so the compiler infers conformance, but the inference is fragile.
- **Why:** A single later addition of a non-`Sendable` field (e.g., a closure or class reference) silently breaks every actor that crosses these types. Swift 6 strict mode amplifies this risk.
- **Action:** Add explicit `Sendable` conformance to every `Domain/Models/*` struct. The change is mechanical and lock-in: the compiler refuses additions that would break sendability.
- **Severity:** Medium

### 3.6 `onProgress` callbacks crossing actor boundaries are not declared `@Sendable`
- **Location:** `Data/ImageCache/ImagePrefetchUseCase.swift:27` (`onProgress: ((ImagePrefetchProgress) -> Void)?`); same shape likely in `Data/Database/ChangeLanguageUseCase` (verify) and any `DynamicSetCatalogBuilder` progress callback.
- **What:** Closures that are invoked from background task groups should be `@Sendable`.
- **Why:** Avoids Swift 6 hard errors and prevents callers from accidentally capturing non-Sendable state.
- **Action:** Change signatures to `onProgress: (@Sendable (ImagePrefetchProgress) -> Void)?`. `InitialSyncUseCase.swift:13` already does this correctly — propagate the pattern.
- **Severity:** Medium

### 3.7 Empty `catch` log-and-swallow in `DynamicSetCatalogBuilder`
- **Location:** `Data/Database/DynamicSetCatalogBuilder.swift:300-303, 343-346, 386-388`
- **What:** Each task-group child swallows errors with `logger?.warning(...)` then returns empty/nil. The aggregate catalog can silently lose entire series or localizations.
- **Why:** Looks like partial success to the caller while the user sees a missing series with no error UI.
- **Action:** Bubble errors through the structured `try await`; track a per-language/per-series failure list in the return value and let the caller decide whether to surface a banner ("some content may be missing — pull to refresh").
- **Severity:** Medium

---

## 4. API modernity

### 4.1 Deprecated `FilterCardsUseCase.execute(cards:filter:)` called 8× per `HomeViewModel.load()`
- **Location:** `Features/Home/HomeViewModel.swift:108-117`
- **What:** Calls a deprecated overload that rebuilds the search index on every call. The deprecation message explicitly points to `BuildCardSearchIndexUseCase` + `execute(cards:index:filter:)`.
- **Why:** O(n) index rebuild per stat — 8× per home screen load. The deprecation will eventually become an error.
- **Action:** Build the index once at the top of `load()`, pass it to each `count(...)` call. Grep for other callers of the deprecated overload.
- **Severity:** High

### 4.2 `@Observable` migration is complete — keep it that way
- **Location:** `App/`, `Features/`, `Domain/` — no `ObservableObject` or `@Published` survives.
- **What:** Positive finding — fully on iOS 17 `@Observable`.
- **Why:** N/A.
- **Action:** Add a SwiftLint custom rule banning `ObservableObject` / `@Published` to lock in the convention.
- **Severity:** Low (housekeeping)

### 4.3 `AsyncImage` is not used anywhere — convention enforced
- **Location:** Grep across `App/`, `Features/`, `DesignSystem/` returns no raw `AsyncImage` usages.
- **What:** All image loading goes through `CachedAsyncImage`.
- **Why:** N/A.
- **Action:** Add a SwiftLint custom rule that flags `AsyncImage(url:` outside `DesignSystem/Components/Core/`.
- **Severity:** Low (housekeeping)

### 4.4 `String(localized:)` is correct; consider `LocalizedStringResource` for parametric strings
- **Location:** `App/L10n+Common.swift`, `Features/*/L10n+*.swift` (e.g., `static let title = String(localized: "foo.title")`).
- **What:** The codebase wraps every key in `String(localized:)`. For static keys this is fine, but for plurals/interpolation `LocalizedStringResource` composes better with `Text(_:tableName:)` and avoids re-evaluating per view render.
- **Why:** Modest correctness/perf opportunity; not urgent.
- **Action:** When introducing new parameterized strings (e.g., `"\(count) cards"`), prefer `LocalizedStringResource` and `Text(_:bundle:)`.
- **Severity:** Low

### 4.5 No legacy iOS 16 navigation API in use
- **Location:** N/A — grep returns no `NavigationView`; all screens use `NavigationStack`.
- **What:** Modern navigation throughout.
- **Why:** N/A.
- **Action:** None.
- **Severity:** Low (positive)

---

## 5. Bugs / logic errors

### 5.1 TCGDex cards reuse `variantID` as `deckLimitID` — breaks deck validation
- **Location:** `Data/Mappers/TCGDexCardMapper.swift:18` (`deckLimitID: variantID`); persisted at `Data/Database/SetCardDownloadUseCase.swift:169` (`deckLimitID: variant.variantID`).
- **What:** `CardIdentity.deckLimitID` is the field used by `ValidateDeckUseCase` and copy-limit logic to group functionally-identical cards. Malie correctly derives it from a normalized localized name (`MalieCardMapper.localizedNameKey`). TCGDex assigns the per-variant `variantID` instead, so two foil variants of the same Pokémon end up in different deck-limit buckets.
- **Why:** Critical: a Standard-format deck with 5 copies of "Bulbasaur" (e.g., 1 holo + 4 regular from the same TCGDex set) will validate as legal when it isn't, and ownership/copy-limit math is wrong across the entire TCGDex catalog. The bug is double-persisted: even if the mapper is fixed, `SetCardDownloadUseCase.swift:169` overrides the mapper's value with `variant.variantID` directly.
- **Action:** (a) In `TCGDexCardMapper`, derive `deckLimitID` from the localized canonical name with the same logic as `MalieCardMapper` (extract a shared `CardIdentityBuilder`). (b) In `SetCardDownloadUseCase.swift:165-177`, use `card.identity.deckLimitID` instead of `variant.variantID`. (c) Add an integration test that imports the same card from both sources and asserts `deckLimitID` matches.
- **Severity:** Critical

### 5.2 Italian UI strings hardcoded across feature views
- **Location:**
  - `Features/Collection/CollectionViewModel.swift:92` — `"Non riesco a caricare le espansioni. Riprova tra poco."`
  - `Features/Collection/CollectionViewModel.swift:10,11` — `"Data di uscita"`, `"Nome"`
  - `Features/Decks/DeckImport/DeckImportView.swift:73-74` — `"• PTCGL / Limitless …"`, `"• Lista italiana …"`
  - `Features/CardDetail/Components/PokemonDetailsView.swift:8` — `Text(verbatim: "Dettagli Pokémon")`
  - `Features/Decks/DeckDetail/DeckDetailView.swift:69, 75-77, 92, 94` — `"Carte totali"`, `"Pokémon"`, `"Trainer"`, `"Energia"`, `"Validazione"`, `"Mazzo valido"`
  - `Features/Home/HomeView.swift:16,20,26` — `"Poké TrainerLab"` and stats labels
  - `Features/Collection/Expansion/ExpansionViewModel.swift` — error string near line 138 (verify)
- **What:** ~15+ user-visible strings that bypass `L10n.*`. The custom SwiftLint rule `no_hardcoded_strings` only catches the `Text("...")` form, so `String` returns from view models and `Text(verbatim:)` slip through.
- **Why:** Violates the L10n contract documented in CLAUDE.md; ships untranslated copy for every non-Italian language; blocks future translation work.
- **Action:** Route every string through `L10n.<Feature>.<key>` and add the key to `Resources/Localizable.xcstrings` for all 6 languages. Tighten the SwiftLint rule to also flag `Text(verbatim:)` containing letters (allow numbers/symbols only) and any `String` literal assigned to `errorMessage`.
- **Severity:** High

### 5.3 `preconditionFailure` on database init crashes the app
- **Location:** `App/AppDependencyContainer.swift:56, 84, 114`
- **What:** Three `do { try AppDatabase.make...() } catch { preconditionFailure(...) }` blocks.
- **Why:** `preconditionFailure` is **not** stripped from release builds (only `assertionFailure` is, and only under `-O`). If `AppDatabase.makeShared()` ever fails on a user device (disk full, sandbox revoked, container migration mid-upgrade), the app force-crashes on launch with no recovery path. Other `init`-time failures (`FileCardOwnershipRepository`, `FileDeckRepository`) already degrade gracefully — DB should too.
- **Action:** Convert to a `Result<AppDependencyContainer, AppStartupError>` or throw from `init`; let `PokeTrainerLabApp.body` show a recovery UI ("Reset database" / "Contact support"). Keep `preconditionFailure` only for paths that are truly unreachable.
- **Severity:** Medium

### 5.4 Misleading code comment about `preconditionFailure` stripping
- **Location:** `Data/Extensions/URL+StaticString.swift:5`
- **What:** Comment reads `"preconditionFailure is stripped in release builds; unreachable for valid literals."`
- **Why:** The first half is wrong (`preconditionFailure` is *not* stripped in release builds — `precondition(false, …)` is removed under `-Ounchecked`, but `preconditionFailure(_:)` always traps). Comments like this become the source of more bugs (cf §5.3).
- **Action:** Rewrite the comment: the safety here comes from the `StaticString` literal type and the fact that hand-written URL strings will not be invalid, not from any release-mode stripping.
- **Severity:** Medium

### 5.5 `BuildCollectionSlotsUseCase` fallback to `variants[0]` is unreachable
- **Location:** `Domain/UseCases/BuildCollectionSlotsUseCase.swift:27`
- **What:** `sortVariants(variants).first ?? variants[0]` — `variants` is a `Dictionary(grouping:)` value array which is guaranteed non-empty, so `.first` is never nil. The `variants[0]` fallback is dead code, but uses unsafe subscripting that would crash if the invariant ever changed.
- **Why:** Defensive-looking but actually fragile. A refactor that introduces empty groups would crash.
- **Action:** Replace with `sortVariants(variants).first ?? variants.first ?? <explicit unreachable>`, or restructure to express the non-emptiness via a `NonEmptyCollection` type / precondition at the entry point.
- **Severity:** Low

### 5.6 Energy `kind` inference uses substring match on lowercased English names
- **Location:** `Data/Mappers/TCGDexCardMapper.swift:151-168`
- **What:** When `dto.energyType` is neither `"Normal"` nor `"Special"`, the mapper falls back to substring-matching `"basic"` / `"base"` / `"special"` in `dto.name.lowercased()`.
- **Why:** Doesn't work for the other 5 languages — Italian "Energia Base", French "Énergie de Base", German "Basis-Energie", etc. — meaning many basic-energy cards in non-English languages get classified as `.unknown`, which `ValidateDeckUseCase` treats as copy-limited.
- **Action:** Drop the substring heuristic; trust `dto.energyType` (and accept `.unknown` when missing). Log unknowns via `logger.warning` during sync so the upstream `energyType` data gap can be tracked.
- **Severity:** Medium

### 5.7 TCGDex `localId` cast to `Int` silently drops promo numbering
- **Location:** `Data/Mappers/TCGDexCardMapper.swift:35-39`
- **What:** `numeric: Int(dto.localId)` returns `nil` for promo numbers like `"SWSH001"`, `"BW47.5"`, `"TG01"`; downstream `BuildCollectionSlotsUseCase.swift:39` sorts nil numeric as `Int.max`, dumping all promos to the bottom of the list out of order.
- **Why:** Visible bug for users browsing promo sets — collector number order is wrong.
- **Action:** Extract a `CollectorNumberParser` that handles letter-prefixed and dotted numbers, mirroring the Malie collector-number parser (`Data/Malie/.../MalieCollectorNumberDTO`).
- **Severity:** Medium

### 5.8 v2 migration backfills every existing card as `source_provider = 'malie'`
- **Location:** `Data/Database/AppDatabase.swift:120-124`
- **What:** `ALTER TABLE pokemonCard ADD COLUMN source_provider TEXT NOT NULL DEFAULT 'malie'` — backfills all existing rows.
- **Why:** Cards previously downloaded from TCGDex (if any reached production) end up labelled as `malie`. Provider-aware codepaths (image URL building, etc.) will be wrong for those rows until the next full re-sync.
- **Action:** If any TCGDex sync ever shipped to a TestFlight build, the v2 migration needs to either re-sync the affected sets or look up provider from `sets_metadata.json` to backfill correctly. If TCGDex was never shipped, document that in the migration's comment.
- **Severity:** Medium

### 5.9 Empty `catch` swallows errors (covered under §3.7)
- See §3.7 for the `DynamicSetCatalogBuilder` per-set / per-language swallowing pattern.
- **Severity:** Medium (tracked at §3.7)

### 5.10 Force-unwrap survey is clean
- **Location:** N/A — grep across `App/Data/Domain/Features` finds zero `try!`, zero `as!`, and zero force-unwrapped `URL(string:)!` or `Bundle.main.url(...)!`.
- **What:** Positive finding.
- **Why:** N/A.
- **Action:** Consider promoting `force_unwrapping` to `error` in `.swiftlint.yml` (currently `warning`) to lock in the practice.
- **Severity:** Low (positive)

---

## 6. Security

### 6.1 No hardcoded credentials, tokens, or PII
- **Location:** Grep over `App/Data/Domain/Features` for `Bearer`, `apiKey`, `Authorization`, `secret` — all clean. TCGDex and Malie are public, unauthenticated APIs; the app stores no user identifiers, telemetry, or analytics events.
- **What:** Positive finding.
- **Action:** Keep it that way; if any auth is added later, mandate Keychain storage (the codebase has no existing precedent to imitate).
- **Severity:** Low (positive)

### 6.2 Image cache documentation says Application Support; code uses Caches
- **Location:** `App/AppDependencyContainer.swift:71` (`cachesURL?.appendingPathComponent("ImageCache", …)`) vs `CLAUDE.md` Image Cache section (`Storage path: ~/Library/Application Support/ImageCache/`).
- **What:** The actual directory is `~/Library/Caches/<bundle-id>/ImageCache/`. CLAUDE.md claims Application Support.
- **Why:** Caches is the *correct* choice (system can purge under storage pressure; images are re-derivable). The docs are wrong — risk is future developers honour the docs and move the cache to Application Support, where it would never be purged and could grow unbounded.
- **Action:** Update `CLAUDE.md` to say Caches; add a one-liner in `ImageDiskCache.init` clarifying why Caches is the correct directory.
- **Severity:** Low

### 6.3 No TLS-bypass / no ATS exemptions
- **Location:** Grep `Info.plist` and entitlement files — no `NSAllowsArbitraryLoads`, no `NSExceptionDomains`.
- **What:** All traffic flows over HTTPS via default `URLSession`.
- **Action:** None.
- **Severity:** Low (positive)

### 6.4 Remote JSON decoded into `Codable` DTOs with no `try!`
- **Location:** `Data/Malie/*`, `Data/TCGDex/*`, `Data/Database/SetCardDownloadUseCase.swift:73,141`.
- **What:** All decodes are `try await` with caller-side error propagation; no trust boundary is crossed via a force-cast.
- **Action:** None.
- **Severity:** Low (positive)

### 6.5 `card_data_json` column persists full raw upstream JSON
- **Location:** `Data/Database/AppDatabase.swift:100`, populated at `SetCardDownloadUseCase.swift:105,175`.
- **What:** The whole raw Malie / TCGDex JSON for each card is stored in SQLite forever.
- **Why:** Privacy: not sensitive (public data). Disk: for a large collection this can balloon to dozens of MB and never shrinks even if the parsed model captures everything needed. If the only purpose is "future re-parsing if the mapper changes", the cost-benefit may warrant dropping the column once the mapper is stable.
- **Action:** Track DB size in TestFlight; if it grows beyond ~50 MB per language, consider a v3 migration that drops `card_data_json` and forces re-sync on demand.
- **Severity:** Low

---

## 7. Performance

### 7.1 `groupedSummaries` rebuilt per ownership summary
- **Location:** `Features/Collection/CollectionViewModel.swift:163-169`
- **What:** Inside `for await (setID, summary) in group`, every received summary triggers `groupedSummaries = makeGroupedSummaries(from: seriesWithSets)` + `applyFilters()` — both O(series × sets).
- **Why:** For 12 series × ~20 sets each = 240 work units, this is ~240² = ~57,600 small operations during the ownership preload, plus a SwiftUI invalidation per iteration. The collection screen visibly stutters during sync on cold launch.
- **Action:** Collect all incoming summaries into a local dictionary first, then call `makeGroupedSummaries` + `applyFilters` once at the end of the loop. Or debounce via a `.task(id:)` driven by an `@Observable` ownership-snapshot version.
- **Severity:** Medium

### 7.2 Sequential `await isCached` per URL during image prefetch
- **Location:** `Data/ImageCache/ImagePrefetchUseCase.swift:36-39`
- **What:** `for url in allURLs { if await !imageCache.isCached(url: url) { pending.append(url) } }` — N actor hops, sequential, for every URL in the catalog (~5,000 for a full sync).
- **Why:** The actor hop dominates the work; the prefetch effectively can't start downloading until thousands of `isCached` checks complete. `isCached` is implemented as a synchronous file-existence check (`FileManager.fileExists(atPath:)`) — but the `await` still serializes through the actor.
- **Action:** Two options: (a) mark `isCached` as `nonisolated` (it accesses no actor state; the underlying `cacheFile` is already `nonisolated`); (b) collect URLs first and use `withTaskGroup` to parallelize the existence checks. Option (a) is the better fix.
- **Severity:** Medium

### 7.3 Per-render `RoundedRectangle` and `Color` construction in view bodies
- **Location:** `Features/Collection/Components/CollectionSetCardView.swift:40,42`; `CollectionSlotThumbnailView.swift:47,49,60`; multiple sites in `Features/CardDetail/`.
- **What:** `RoundedRectangle(cornerRadius: PTLCornerRadius.md)` and similar are constructed inline; SwiftUI rebuilds them on every render of every cell.
- **Why:** In a `LazyVGrid` rendering hundreds of cards, this is hot per-frame allocation.
- **Action:** Lift to file-scope `private let cornerShape = RoundedRectangle(cornerRadius: PTLCornerRadius.md)` or use `.clipShape(.rect(cornerRadius: ...))` (cheaper, no allocation).
- **Severity:** Low

### 7.4 `card_data_json` re-decoding cost when reading cards
- **Location:** `Data/Database/Repositories/GRDBCardRepository.swift` (verify), `Data/Mappers/PokemonCardRecordMapper.swift`
- **What:** Each card row stores the raw upstream JSON in `card_data_json`. If the repository re-decodes JSON-per-card to surface a domain model, expansion screens that load 250+ cards will pay a JSON decode per card per query.
- **Why:** Suspected hot path; needs verification with Instruments. If true, the v1 schema's `card_data_json` should be replaced with denormalized columns or a cached parsed-model column.
- **Action:** Profile a cold expansion-screen open in Instruments → CPU profiler. If `JSONDecoder.decode` is in the top 5, design a denormalized v3 schema for the hot fields.
- **Severity:** Medium (pending profiling)

### 7.5 `applyFilters()` runs synchronously on every `searchText` keystroke
- **Location:** `Features/Collection/CollectionViewModel.swift:27-33`; same pattern in `Features/Search/SearchViewModel.swift` and `Features/Collection/Expansion/ExpansionViewModel.swift`.
- **What:** `searchText` and `sortMode` `didSet` invoke `applyFilters()` synchronously. For collections of ≥1000 items this can introduce visible typing lag.
- **Why:** SwiftUI re-render + filter computation on the same dispatch.
- **Action:** Debounce input (`.task(id: searchText)` with a 200ms `Task.sleep`) or move the filter to a background task and publish results back.
- **Severity:** Medium

### 7.6 `HomeViewModel` runs 8 full-collection scans plus 3 explicit `.filter`s on cold load
- **Location:** `Features/Home/HomeViewModel.swift:36-105`
- **What:** Eight `count(...)` calls plus three `cards.filter { ... }` over the full card array per language.
- **Why:** Combined with §4.1, this is the dominant cost of the Home screen. With ~2,000 cards per language, that's tens of thousands of predicate evaluations per `load()`.
- **Action:** Fix §4.1 first (single index). Consider expressing the stats as a single fold over `cards` (one pass) that increments multiple counters.
- **Severity:** Medium

---

## 8. SwiftUI / UI

### 8.1 Hardcoded `.white` / `.black` colors bypass `PTLColors`
- **Location:**
  - `Features/Collection/Expansion/ExpansionView.swift:130` — `.foregroundStyle(.white)`
  - `Features/Search/SearchView.swift:140` — `.foregroundStyle(.white)`
  - `Features/Decks/DeckDetail/DeckDetailView.swift:53,56,242` — `.white`, `Color.black.opacity(0.75)`
  - `Features/CardDetail/Components/CardDetailFullscreenSheet.swift:32` — `Color.black`
  - `Features/CardDetail/CardDetailStringMapper.swift:59` — ternary returns `Color.black.opacity(0.65)` / `.white`
  - `DesignSystem/Components/Core/PTLVariantBadge.swift:21`, `PTLOwnershipBadge.swift:14,21`, `PTLSelectionCheckmark.swift:17,24` — design-system tokens also use raw `.white`
- **What:** Direct color literals instead of `PTLColors.*` tokens.
- **Why:** Violates the design system convention (CLAUDE.md "Colors" section). Most don't break dark mode today because they're paired with explicit dark backgrounds, but the lack of tokens makes future theming changes painful.
- **Action:** Introduce semantic tokens (`PTLColors.onAccent`, `PTLColors.modalBackground`, `PTLColors.toastBackground`, `PTLColors.badgeOnDark`) and replace each call site.
- **Severity:** Medium

### 8.2 Hardcoded UI strings (overlaps with §5.2)
- See §5.2 for the full list. Treated under the L10n bucket since the issue is correctness, not style.
- **Severity:** High (tracked at §5.2)

### 8.3 Missing `accessibilityLabel` on system icons and tappable cells
- **Location:** Search-result rows, collection cells, deck cells across `Features/`, e.g., `SearchResultRowView.swift:~43`, `CollectionSlotThumbnailView.swift`, `Features/Decks/DecksView.swift:84-92`.
- **What:** `Image(systemName:)` chips lack labels; whole-row `NavigationLink` cells don't aggregate their text into a single VoiceOver announcement.
- **Why:** VoiceOver users hear "image, image, button" instead of "Bulbasaur, 001/236, owned 2 of 4, button".
- **Action:** Add `accessibilityElement(children: .combine)` on row containers + targeted `accessibilityLabel` on decorative icons.
- **Severity:** Medium

### 8.4 `CardDetailFullscreenSheet` lacks accessibility hint for gestures
- **Location:** `Features/CardDetail/Components/CardDetailFullscreenSheet.swift:30-67`
- **What:** Pinch-to-zoom and drag-to-tilt are gesture-only with no accessibility hint.
- **Why:** VoiceOver users have no signal that gestures exist on this screen.
- **Action:** Add `.accessibilityHint(L10n.CardDetail.fullscreenHint)` describing the gestures; add `.accessibilityValue` reflecting current zoom level.
- **Severity:** Low

### 8.5 `motionManager` lives in `@State` with a captured initializer side-effect
- **Location:** `Features/CardDetail/Components/CardDetailFullscreenSheet.swift:18-22`
- **What:** `@State private var motionManager: CMMotionManager = { let m = CMMotionManager(); m.deviceMotionUpdateInterval = ...; return m }()`. A heavy framework object is allocated unconditionally for every instance of the view, even on devices without device-motion.
- **Why:** Wasteful, and combined with §3.2 makes the motion lifecycle harder to reason about.
- **Action:** Move motion state into a `@MainActor` `@Observable MotionTracker` injected via the view's init. Allocate the `CMMotionManager` lazily inside `startMotionTracking()`.
- **Severity:** Medium

### 8.6 `SetsView` is a placeholder
- **Location:** `Features/Sets/SetsView.swift`
- **What:** Documented in CLAUDE.md as "placeholder"; verify it's still wired into the tab bar.
- **Why:** If unused, removing it deletes dead routing.
- **Action:** Either delete or implement; do not leave indefinitely.
- **Severity:** Low

### 8.7 `Bindable(viewModel)` pattern is consistent — positive finding
- **Location:** `CollectionView.swift:50`, `ExpansionView.swift:47`, `SearchView.swift:32`, `DecksView.swift:79`, `DeckImportView.swift:31,64`, `DeckDetailView.swift:79`.
- **What:** Consistent iOS 17 idiom for surfacing `@Observable` bindings to controls.
- **Action:** None.
- **Severity:** Low (positive)

---

## 9. Dead code / duplication / refactor

### 9.1 Oversized files
- **Location:**
  - `Data/Database/DynamicSetCatalogBuilder.swift` — 473 lines
  - `Data/Mappers/MalieCardMapper.swift` — 424 lines; enum body 365 lines (over the 300-line SwiftLint threshold)
  - `Features/Collection/Expansion/ExpansionViewModel.swift` — 335 lines
  - `Features/Collection/Expansion/ExpansionView.swift` — 313 lines
  - `Features/Settings/SettingsView.swift` — 300 lines
- **What:** Files have grown beyond the conventional limits and bundle multiple concerns.
- **Why:** Hard to scan; high blast radius for any change; reviews drift.
- **Action:** Concrete splits:
  - `MalieCardMapper` → `MalieCardMapper` (entry) + `MalieRuleBlockMapper` + `MalieEnergyMapper` + `MalieFoilMapper`
  - `DynamicSetCatalogBuilder` → keep orchestration; extract `TCGDexSeriesFetcher`, `LocalizedSetNamesFetcher`, `SetCatalogAssembler`
  - `ExpansionViewModel` → `ExpansionViewModel` + `ExpansionViewModel+Filtering.swift` + `ExpansionViewModel+Sorting.swift` + `ExpansionViewModel+Selection.swift`
  - `ExpansionView` → header / grid / options toolbar subviews
  - `SettingsView` → `SettingsProfileSection` / `SettingsDatabaseSection` / `SettingsDebugSection`
- **Severity:** High (maintainability)

### 9.2 Duplicated card-mapper structure between Malie and TCGDex
- **Location:** `Data/Mappers/TCGDexCardMapper.swift:4-51` vs `Data/Mappers/MalieCardMapper.swift:6-45`
- **What:** Both mappers build a `PokemonCard` from a DTO via parallel `CardIdentity` / `CardRarity` / `CardImages` / `PokemonDetails` / rule mapping. The §5.1 bug exists because the two mappers diverged on `deckLimitID`.
- **Why:** Future fields will diverge again. The duplication directly enabled the Critical bug.
- **Action:** Extract `CardIdentityBuilder`, `CardImagesBuilder`, `CardRulesBuilder` as shared collaborators that both mappers compose; differences become small, reviewable, and testable. Cross-test both mappers against the same identity inputs.
- **Severity:** Medium

### 9.3 Duplicated file-repository scaffolding
- **Location:** `Data/Decks/FileDeckRepository.swift:26-40`, `Data/Ownership/FileCardOwnershipRepository.swift:29-45`, `Data/ExpansionMetadata/FileExpansionMetadataCacheStore.swift:27-38`, `Data/Cache/FileDataCacheStore.swift:14-22`.
- **What:** Each `File*Repository` repeats the same boilerplate: resolve `.applicationSupportDirectory`, append a subdir, `createDirectory(...)`, configure a `JSONEncoder` with `.prettyPrinted, .sortedKeys` and `.iso8601`, configure a `JSONDecoder` with `.iso8601`.
- **Why:** Pure duplication; any change to the policy (e.g., switching to atomic writes or compact JSON) requires editing 4 files in lockstep.
- **Action:** Add a `FileRepositorySupport` namespace with `makeApplicationSupportURL(subdirectory:filename:)`, `defaultEncoder()`, `defaultDecoder()`. Replace per-file copies.
- **Severity:** Medium

### 9.4 Long parameter lists
- **Location:** `Data/Database/DynamicSetCatalogBuilder.swift:195` (6 params); `Tests/PokeTrainerLabTests/Domain/TestPokemonCardFactory.swift:5` (7 params).
- **What:** Both flagged by SwiftLint `function_parameter_count`.
- **Why:** Hard to call correctly; refactors break all sites.
- **Action:** Replace with input structs (`MalieSetInputs`, `TestPokemonCardConfig`). For the test factory, consider a default-driven builder.
- **Severity:** Low

### 9.5 In-memory repositories as silent fallbacks
- **Location:** `Data/Decks/InMemoryDeckRepository.swift`, `Data/Ownership/InMemoryCardOwnershipRepository.swift`, used at `App/AppDependencyContainer.swift:37,44`.
- **What:** Used only when the file-backed repository fails to initialize. Not exercised by tests in that path.
- **Why:** Silent data-loss surface: if the file repo init fails, the user's decks/ownership are lost after one session with no UI signal.
- **Action:** Either (a) surface the fallback in a warning banner, or (b) make file-init failure fatal-but-recoverable (show an error UI, offer "Reset storage").
- **Severity:** Medium

### 9.6 Two parallel data sources without deprecation guidance
- **Location:** `Data/Malie/` (17 files) and `Data/TCGDex/` (10 files); both wired in `App/AppDependencyContainer.swift:136-146` and `163-173`.
- **What:** Some sets are loaded from Malie, others from TCGDex (chosen by `setDTO.isTCGDex`). The boundary is implicit in `sets_metadata.json` and not documented.
- **Why:** Future developers won't know which loader is authoritative for what; harder to evolve either subsystem.
- **Action:** Add a `Data/Malie/README.md` and `Data/TCGDex/README.md` explaining: what each loader provides, which fields it owns authoritatively, and whether one is on a deprecation path.
- **Severity:** Low

### 9.7 Mock repository's deck-import method is a silent no-op
- **Location:** `Data/Mock/MockCardRepository.swift:49-51`
- **What:** `cards(setAbbreviation:collectorNumber:language:)` returns `[]` with a comment "not supported in bundled/preview environment".
- **Why:** Any preview that exercises deck import will silently report "card not found" instead of falling back to a sample card.
- **Action:** Either implement minimally with seed data or `fatalError` in DEBUG so previews scream.
- **Severity:** Low

### 9.8 `CardDetailStringMapper.swift` (173 lines) — verify it has callers
- **Location:** `Features/CardDetail/CardDetailStringMapper.swift`
- **What:** Static formatter enum; need to confirm it's still referenced from `CardDetailView` / detail subviews and not orphaned by a refactor.
- **Why:** Orphaned helpers compile into the app and hide.
- **Action:** Grep for callers; if used in one place, consider inlining; if unused, delete.
- **Severity:** Low

### 9.9 No `#if false` blocks; no commented-out code; no TODO/FIXME/HACK markers
- **Location:** Grep across all source dirs — clean.
- **What:** Positive finding.
- **Action:** None.
- **Severity:** Low (positive)

### 9.10 No bare `print()` calls in source
- **Location:** Grep clean across `App/Data/Domain/Features`.
- **What:** Positive finding.
- **Action:** Keep `no_bare_print` lint enabled.
- **Severity:** Low (positive)

---

## 10. Cross-cutting recommendations

These aren't single-site findings — they are patterns worth applying repo-wide.

1. **Flip the project to Swift 6 mode and clean up the resulting warnings.** Most are already warnings today (see §3.1, §3.6, §5.10). Doing this in one focused PR is cheaper than cleaning up site-by-site over time.
2. **Centralize card-identity derivation.** Extract a `CardIdentityBuilder` used by *both* mappers. §5.1 happened because two mappers diverged silently. Once shared, add a test asserting `Malie<>TCGDex` parity for any card present in both sources.
3. **Add SwiftLint custom rules to lock in the discipline you already practice:** ban `ObservableObject` / `@Published`; ban `AsyncImage(url:` outside `DesignSystem`; expand `no_hardcoded_strings` to flag `Text(verbatim:)` containing letters and string literals assigned to `errorMessage`; promote `force_unwrapping` from `warning` to `error`.
4. **Adopt explicit `Sendable` on Domain models** (§3.5). Mechanical change with high leverage in Swift 6.
5. **Add an L10n CI gate** — fail the build if `Localizable.xcstrings` is missing keys that exist in `L10n+*.swift`, and vice versa. Today, both directions are manual.
6. **Standardize the ViewModel cancellation pattern.** Document the `nonisolated(unsafe) Task<...>` + `deinit cancel` pattern as the convention; replace `Task.detached` in `SearchViewModel` (§3.3) with the standard form.
7. **Surface storage-init failures to the user** instead of crashing (§5.3) or silently falling back (§9.5). Both are forms of hidden data loss.
8. **Plan a `card_data_json` audit** (§6.5, §7.4). Either drop the column or treat it as an authoritative cache and stop re-decoding it per render.

---

## 11. What was NOT audited

Explicit out-of-scope list so the next reviewer knows the gaps:

- **Algorithmic correctness** of `ValidateDeckUseCase`, `ParseDeckImportUseCase`, and the master-set ownership math beyond identity-key correctness (covered) — no end-to-end fuzz testing of edge cases (multi-energy decks, multi-set promos, Italian / German diacritic edge cases).
- **GRDB query plans / index efficacy** under realistic data sizes — needs an Instruments session with a populated DB.
- **Image cache eviction / cap** — `ImageDiskCache` has no max-size or LRU; if cache exceeds the user's disk quota the OS will purge it (Caches dir), but behavior under that purge is untested.
- **TCGDex / Malie schema drift** — the catalog files are pinned by hash (`malieHash`) but there's no client-side enforcement that hashes match what's served; a silent upstream change could break parsing.
- **Snapshot / UI tests** — only XCTest unit tests audited.
- **Localization wording quality** — strings are checked for *presence* in `L10n`, not translation correctness.
- **Instruments profiling** for the suspected hot paths in §7.4 and §7.5.
- **Build settings / Xcode scheme** beyond what's expressed in `project.yml`.
- **Third-party SPM dependencies** (GRDB, etc.) treated as black boxes.
- **App entitlements / privacy manifests** for iOS 17+ submission requirements.

---

## 12. Verification

For each Critical and High finding, the exact lines that prove the claim — open and confirm before merging fixes.

- **§5.1 (Critical)** — open `Data/Mappers/TCGDexCardMapper.swift:11-21` (struct init sets `deckLimitID: variantID`). Then `Data/Database/SetCardDownloadUseCase.swift:165-177` (record insert uses `variant.variantID` as `deckLimitID`, bypassing the mapper). Compare with `Data/Mappers/MalieCardMapper.swift:6-45` for the correct derivation.
- **§3.1 (High)** — open `Features/Collection/CollectionViewModel.swift:137-176`. Five compiler warnings on lines 166-168 (`ownershipBySetID`, `groupedSummaries`, `seriesWithSets`, two implicit `self`); reproducible with `xcodebuild ... build 2>&1 | grep "Swift 6"`.
- **§3.2 (High)** — open `Features/CardDetail/Components/CardDetailFullscreenSheet.swift:179-194`. The closure passed to `motionManager.startDeviceMotionUpdates(to: .main)` lacks any `@MainActor` annotation but mutates `tiltX` / `tiltY` (declared `@State` at lines 15-16).
- **§4.1 (High)** — open `Features/Home/HomeViewModel.swift:108-117`. `count(...)` calls `filterCardsUseCase.execute(cards:filter:)` — the deprecated overload. `xcodebuild` emits the deprecation at line 112.
- **§5.2 (High)** — open `Features/Collection/CollectionViewModel.swift:10,11,92`; `Features/Decks/DeckDetail/DeckDetailView.swift:69,75-77,92,94`; `Features/Decks/DeckImport/DeckImportView.swift:73-74`. Italian copy outside `L10n`.
- **§9.1 (High)** — `wc -l Data/Database/DynamicSetCatalogBuilder.swift Data/Mappers/MalieCardMapper.swift` returns 473 and 424 respectively; SwiftLint `type_body_length` already fires on the enum.
- **§5.3 (Medium)** — open `App/AppDependencyContainer.swift:54-57, 78-86, 111-115`. All three `do/catch` blocks call `preconditionFailure`.
- **§5.4 (Medium)** — open `Data/Extensions/URL+StaticString.swift:1-12`. Line 5 carries the incorrect claim.
- **§7.1 (Medium)** — open `Features/Collection/CollectionViewModel.swift:163-169`. The `for await` rebuilds `groupedSummaries` once per iteration.
- **§7.2 (Medium)** — open `Data/ImageCache/ImagePrefetchUseCase.swift:36-39`. Sequential `await !imageCache.isCached(...)` across the entire URL list.