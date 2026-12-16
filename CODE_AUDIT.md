# PokeTrainerLab Code Audit

Snapshot date: 2026-06-30

Scope: read-only audit of app, feature, design system, data, domain, package, test, CLI, and `tools/ASEF` Swift sources. Excluded generated Xcode project internals, `.build` checkouts, `.git`, `.codegraph`, and third-party internals.

Compiler ground truth: `xcodebuild -project PokeTrainerLab.xcodeproj -scheme PokeTrainerLab -configuration Debug build CODE_SIGNING_ALLOWED=NO -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.4.1'` succeeded. The only visible build warning was App Intents metadata extraction being skipped because no AppIntents dependency was found; no project Swift concurrency or deprecation warnings surfaced in this build mode.

Repository shape: 732 Swift files were found when excluding `.git` and `Dead`; 19,326 Swift LOC were found when also excluding `Pods` and nested `.build` directories. No `.metal` files were found.

## 1. Executive summary

1. **[High] TCGDex partial detail failures are swallowed and can persist incomplete sets** - §5.1 - `PokeTrainerLabData/Sources/PokeTrainerLabData/DataSources/TCGDex/TCGDexCardDataSource.swift:269-278`
2. **[Medium] `card(id:)` ignores the language component of a composite card key** - §5.2 - `PokeTrainerLabData/Sources/PokeTrainerLabData/Persistence/Repositories.swift:94-104`
3. **[Medium] Newly selected metadata-only languages can be forgotten after restart** - §5.3 - `Features/Settings/UserProfileViewModel.swift:41-48`
4. **[Medium] Data-quality validation compares lowercase persisted card types to uppercase strings** - §5.4 - `PokeTrainerLabData/Sources/PokeTrainerDataCLI/Validation/DataQualityValidator.swift:148-167`
5. **[Medium] Home diagnostics use the full card catalog while labelling counts as current-language** - §5.5 - `Features/Home/HomeViewModel.swift:80-101`
6. **[Medium] `nonisolated(unsafe)` task handles opt out of main-actor checking** - §3.1 - `App/BackgroundCardSyncCoordinator.swift:37-70`
7. **[Medium] `@unchecked Sendable` hides shared file/cache helper state** - §3.2 - `PokeTrainerLabData/Sources/PokeTrainerLabData/Infrastructure/ExpansionMetadata/FileExpansionMetadataCacheStore.swift:4-8`
8. **[Medium] Image loading bypasses HTTP status validation** - §7.1 - `Data/ImageCache/ImageDiskCache.swift:20-29`
9. **[Medium] On-demand sync failures are logged but not surfaced to the expansion UI** - §5.6 - `Features/Collection/Expansion/ExpansionViewModel.swift:134-142`
10. **[Medium] Provider mapper identity logic is duplicated and cross-coupled** - §9.1 - `PokeTrainerLabData/Sources/PokeTrainerLabData/DataSources/Malie/MalieMapper.swift:200-213`

## 2. Quick wins

### 2.1 Fix stale uppercase SQL diagnostic query
- **Location:** `PokeTrainerLabData/Sources/PokeTrainerDataCLI/Reporting/SQLDebugQueryCatalog.swift:13-17`
- **What:** The debug query searches for `card_type = 'UNKNOWN'` while persisted values are written from lowercase enum raw values.
- **Why:** The query misses actual unknown rows and makes the generated remediation SQL misleading.
- **Action:** Use the persisted value or a case-insensitive comparison in the debug query.
- **Severity:** Low

### 2.2 Replace hardcoded user-facing strings in card detail
- **Location:** `Features/CardDetail/CardDetailView.swift:47-58`, `Features/CardDetail/CardDetailView.swift:129-144`, `Features/CardDetail/CardDetailView.swift:207-210`, `Features/CardDetail/CardDetailView.swift:255-260`
- **What:** Several visible Italian strings and labels are embedded directly in the view instead of the feature `L10n` namespace.
- **Why:** They bypass the `.xcstrings` workflow and the repo's hardcoded-string rule.
- **Action:** Move the strings into `Features/CardDetail/L10n+CardDetail.swift` and `Resources/Localizable.xcstrings`.
- **Severity:** Low

### 2.3 Replace hardcoded user-facing strings in expansion
- **Location:** `Features/Collection/Expansion/ExpansionView.swift:47-55`, `Features/Collection/Expansion/ExpansionView.swift:149-176`, `Features/Collection/Expansion/ExpansionView.swift:207-228`
- **What:** Search prompts, toolbar text, loading text, empty-state titles, and summary strings are built inline.
- **Why:** This violates the feature localization rule and makes future language work brittle.
- **Action:** Add collection expansion localization keys and keep only formatted technical values inline.
- **Severity:** Low

### 2.4 Replace raw colors in deck and card detail UI
- **Location:** `Features/Decks/DeckDetail/DeckDetailView.swift:52-58`, `Features/Decks/DeckDetail/DeckDetailView.swift:70-74`, `Features/Decks/DeckDetail/DeckDetailView.swift:95-150`, `Features/CardDetail/Components/CardDetailHeroView.swift:33-38`
- **What:** Production SwiftUI views use `.white`, `.black`, `.red`, `.green`, and `.orange` directly.
- **Why:** The project rule requires semantic `PTLColors` tokens to preserve dark-mode and theme consistency.
- **Action:** Introduce or reuse semantic tokens for destructive, warning, success, overlay, and badge text colors.
- **Severity:** Low

### 2.5 Use typed errors for silent cache fallback states
- **Location:** `DesignSystem/Components/Core/CachedAsyncImage.swift:60-72`
- **What:** The no-cache fallback returns silently when bytes cannot be decoded as an image.
- **Why:** The view remains in its prior phase rather than surfacing a failure state, making broken assets harder to diagnose.
- **Action:** Match `ImageDiskCache` behavior by setting `.failure` with a typed invalid-image error.
- **Severity:** Low

### 2.6 Add accessible labels to selection grid cards
- **Location:** `Features/Collection/Expansion/ExpansionView.swift:231-264`
- **What:** In selection mode, each card slot is a plain `Button` wrapping an image-heavy thumbnail without an explicit accessibility label/value.
- **Why:** VoiceOver users need the card name, selected state, and ownership count to make bulk-selection decisions.
- **Action:** Add an accessibility label/value on the button or thumbnail component using the representative card and selection state.
- **Severity:** Low

## 3. Concurrency

### 3.1 Main-actor task handles opt out with `nonisolated(unsafe)`
- **Location:** `App/BackgroundCardSyncCoordinator.swift:37-70`, `Features/Collection/CollectionViewModel.swift:46-72`
- **What:** `@MainActor` observable types store mutable task handles in `nonisolated(unsafe)` properties and cancel or replace them from lifecycle methods.
- **Why:** This removes compiler data-race checking from state that controls cancellation and task replacement.
- **Action:** Keep task handles main-actor isolated and cancel from explicit main-actor methods, or adopt an isolated teardown pattern when the toolchain supports it.
- **Severity:** Medium

### 3.2 Metadata cache store uses unchecked sendability around shared helpers
- **Location:** `PokeTrainerLabData/Sources/PokeTrainerLabData/Infrastructure/ExpansionMetadata/FileExpansionMetadataCacheStore.swift:4-8`, `PokeTrainerLabData/Sources/PokeTrainerLabData/Infrastructure/ExpansionMetadata/FileExpansionMetadataCacheStore.swift:41-73`
- **What:** `FileExpansionMetadataCacheStore` is `@unchecked Sendable` while sharing `FileManager`, `JSONEncoder`, and `JSONDecoder` across async reads and writes.
- **Why:** Metadata preloading uses task groups, so this implementation relies on unchecked thread-safety for file and encoding helpers.
- **Action:** Make the cache store an actor, or use per-operation encoders/decoders and serialize file operations.
- **Severity:** Medium

### 3.3 User defaults repositories bypass sendability checking
- **Location:** `PokeTrainerLabData/Sources/PokeTrainerLabData/Infrastructure/UserDefaults/UserDefaultsUserProfileRepository.swift:4-17`, `PokeTrainerLabData/Sources/PokeTrainerLabData/Infrastructure/UserDefaults/UserDefaultsSyncStateRepository.swift:4-25`
- **What:** UserDefaults-backed repositories are `@unchecked Sendable`; the profile repository also stores shared encoder/decoder instances.
- **Why:** These repositories can cross concurrency domains through `Sendable` protocols while their implementations are not compiler-verified.
- **Action:** Prefer local encoder/decoder construction for profile operations and document or isolate UserDefaults access.
- **Severity:** Low

### 3.4 Actor caches do check-then-act work across awaits
- **Location:** `PokeTrainerLabData/Sources/PokeTrainerLabData/DataSources/TCGDex/TCGDexCardDataSource.swift:59-88`, `PokeTrainerLabData/Sources/PokeTrainerLabData/DataSources/TCGDex/TCGDexCardDataSource.swift:215-228`
- **What:** The TCGDex actor checks cache dictionaries, awaits remote fetch work, then writes cached values.
- **Why:** Actor reentrancy allows duplicate callers for the same key to start duplicate network work before the first write lands.
- **Action:** Track in-flight tasks by language/set key or re-check caches after awaited work before writing.
- **Severity:** Low

### 3.5 Strict concurrency is not enabled in the shared project settings
- **Location:** `project.yml:21-27`
- **What:** The XcodeGen settings use `SWIFT_VERSION: 5.10` without a strict-concurrency lane.
- **Why:** The clean build does not prove Swift 6 data-race safety, so unchecked sendability and unsafe nonisolated patterns remain easy to miss.
- **Action:** Add a staged strict-concurrency verification lane before changing the app's default language mode.
- **Severity:** Low

## 4. API modernity

### 4.1 No project deprecation warnings surfaced in the audited build
- **Location:** `project.yml:61-69`
- **What:** The Debug build completed without project Swift deprecation warnings; the only warning visible was App Intents metadata extraction being skipped.
- **Why:** This is good signal, but the current project build mode is not a complete modern-concurrency check.
- **Action:** Keep the existing build as the fast lane and add a separate stricter diagnostic lane for Swift 6 migration work.
- **Severity:** Low

### 4.2 Clipboard export is wired directly in a SwiftUI view
- **Location:** `Features/Decks/DeckDetail/DeckDetailView.swift:252-260`
- **What:** `UIPasteboard.general` is called directly from the SwiftUI view.
- **Why:** This is not a crash bug, but it couples platform side effects to rendering code and makes export behavior harder to test.
- **Action:** Move clipboard writing behind a small injected platform service or ViewModel action when export grows beyond this single button.
- **Severity:** Low

## 5. Bugs / logic errors

### 5.1 TCGDex detail failures are swallowed and can persist incomplete sets
- **Location:** `PokeTrainerLabData/Sources/PokeTrainerLabData/DataSources/TCGDex/TCGDexCardDataSource.swift:108-119`, `PokeTrainerLabData/Sources/PokeTrainerLabData/DataSources/TCGDex/TCGDexCardDataSource.swift:143-154`, `PokeTrainerLabData/Sources/PokeTrainerLabData/DataSources/TCGDex/TCGDexCardDataSource.swift:197-207`, `PokeTrainerLabData/Sources/PokeTrainerLabData/DataSources/TCGDex/TCGDexCardDataSource.swift:269-278`
- **What:** Series, set, and card detail fetch/decode failures are converted to `nil`; missing card details are then dropped while the sync can still complete.
- **Why:** A transient 429, 5xx, or decode mismatch can create partial metadata or card sets without producing a `SyncFailure`, which is user-visible data loss for collection/deck decisions.
- **Action:** Aggregate per-detail failures and fail, retry, or report partial coverage when required details are missing above an explicit threshold.
- **Severity:** High

### 5.2 `card(id:)` ignores language despite composite card storage
- **Location:** `PokeTrainerLabDomain/Sources/PokeTrainerLabDomain/Models/Cards/PokemonCard.swift:5-8`, `PokeTrainerLabData/Sources/PokeTrainerLabData/Persistence/AppDatabase+Migrations.swift:56-60`, `PokeTrainerLabData/Sources/PokeTrainerLabData/Persistence/Repositories.swift:94-104`
- **What:** Cards are stored under composite `(id, language)`, but `GRDBCardRepository.card(id:)` filters only by `id` and returns the first row.
- **Why:** Once multiple localized rows exist, detail loading can return the wrong language or an arbitrary row for a card ID.
- **Action:** Either make `PokemonCard.ID` truly globally unique at persistence level or replace this API with a language-scoped lookup.
- **Severity:** Medium

### 5.3 Metadata-only language downloads can be forgotten after restart
- **Location:** `Features/Settings/UserProfileViewModel.swift:41-48`, `Features/Settings/UserProfileViewModel.swift:68-82`
- **What:** Selecting a new language syncs metadata only and inserts the language into memory, but `loadDownloadedLanguages()` later derives downloaded languages only from `pokemon_card` rows.
- **Why:** After restart, a metadata-only language with no opened expansion has no card rows, so the UI can treat it as not downloaded and prompt another download.
- **Action:** Discover availability from `card_set` metadata or persist a language sync state separate from card rows.
- **Severity:** Medium

### 5.4 Data-quality validator compares persisted lowercase card types to uppercase strings
- **Location:** `PokeTrainerLabData/Sources/PokeTrainerLabData/Persistence/RecordMappers.swift:79`, `PokeTrainerLabData/Sources/PokeTrainerDataCLI/Commands/CommandSupport.swift:100-115`, `PokeTrainerLabData/Sources/PokeTrainerDataCLI/Validation/DataQualityValidator.swift:148-167`, `PokeTrainerLabData/Sources/PokeTrainerDataCLI/Validation/DataQualityValidator.swift:187-203`
- **What:** Card types are persisted from lowercase raw values, while validator counts and warnings compare against uppercase names.
- **Why:** Type counts and missing-detail warnings become false negatives, so data-quality reports can say mappings are clean when they are not.
- **Action:** Normalize `cardType` once when loading diagnostic rows or compare against domain raw values consistently.
- **Severity:** Medium

### 5.5 Home diagnostics mix all-language card stats with current-language labels
- **Location:** `Features/Home/HomeViewModel.swift:80-101`, `Features/Home/HomeViewModel.swift:110-140`, `Features/Home/HomeView.swift:60-63`, `PokeTrainerLabData/Sources/PokeTrainerLabData/Persistence/Repositories.swift:79-82`
- **What:** Home loads `cardRepository.cards()` for the whole database, then displays `cardsCount` under labels that say "lingua corrente".
- **Why:** Once more than one language is synced, the dashboard can overcount the active language and mislead diagnostics.
- **Action:** Add language-scoped aggregate queries or a language-scoped card repository method for Home statistics.
- **Severity:** Medium

### 5.6 On-demand expansion sync failures are not surfaced to users
- **Location:** `Features/Collection/Expansion/ExpansionViewModel.swift:134-142`, `Features/Collection/Expansion/ExpansionView.swift:149-176`
- **What:** If `syncCards` reports failures, the ViewModel logs a warning, reloads cards, and clears `isDownloadingCards` without setting `errorMessage`.
- **Why:** A failed empty expansion can appear as an empty search/no-cards state instead of a retryable download failure.
- **Action:** Treat `result.hasFailures` as a load error when no cards were recovered, and preserve a retry action.
- **Severity:** Medium

### 5.7 Pricing sync failures are swallowed
- **Location:** `PokeTrainerLabData/Sources/PokeTrainerLabData/Sync/SyncOrchestrator.swift:153-175`
- **What:** Card sync always calls `syncPricingIfAvailable`, but pricing fetch and save errors are ignored with `try?`.
- **Why:** Pricing is secondary, but silent failures make it hard to explain missing prices in diagnostics or UI.
- **Action:** Track pricing failures separately from card failures and include them in diagnostics or non-blocking sync metadata.
- **Severity:** Low

### 5.8 Card detail error strings bypass localization
- **Location:** `Features/CardDetail/CardDetailViewModel.swift:67-73`, `Features/CardDetail/CardDetailViewModel.swift:145-148`
- **What:** Error messages are hardcoded in the ViewModel.
- **Why:** They bypass the L10n surface and can diverge from app language choices.
- **Action:** Move these messages into the CardDetail L10n namespace.
- **Severity:** Low

## 6. Security

### 6.1 No critical security exposure found in audited source
- **Location:** `PokeTrainerLabData/Sources/PokeTrainerLabData/DataSources/Protocols/HTTPDataClient.swift:26-37`, `PokeTrainerLabData/Sources/PokeTrainerLabData/Persistence/Repositories.swift:117-128`
- **What:** The main HTTP data client validates non-2xx status codes, and the inspected SQL search path uses bound arguments with escaping for LIKE wildcards.
- **Why:** These reduce obvious network and SQL-injection risks in the audited paths.
- **Action:** Keep using `HTTPDataClient` and bound SQL arguments for new data-source and persistence code.
- **Severity:** Low

### 6.2 Image fetch paths do not share the HTTP boundary
- **Location:** `Data/ImageCache/ImageDiskCache.swift:20-29`, `DesignSystem/Components/Core/CachedAsyncImage.swift:60-72`
- **What:** Image requests use raw `URLSession.data(from:)` instead of the validating `HTTPDataClient`.
- **Why:** This is not a sensitive-data leak, but it creates inconsistent network validation and logging between JSON and image downloads.
- **Action:** Add a small image HTTP boundary that validates status codes and reports typed errors.
- **Severity:** Low

## 7. Performance

### 7.1 Image loading does not validate HTTP status or coalesce cache misses
- **Location:** `Data/ImageCache/ImageDiskCache.swift:20-29`, `Data/ImageCache/ImageDiskCache.swift:42-47`, `DesignSystem/Components/Core/CachedAsyncImage.swift:40-56`
- **What:** Cache misses start downloads without checking HTTP status, and concurrent callers for the same missing URL can each start a download before the actor writes the file.
- **Why:** Image-heavy grids can waste bandwidth and CPU, and 404/HTML responses can degrade into decode errors.
- **Action:** Validate HTTP responses and track in-flight image tasks by cache key.
- **Severity:** Medium

### 7.2 Home builds full-card search indexes for diagnostics
- **Location:** `Features/Home/HomeViewModel.swift:83-101`, `Features/Home/HomeViewModel.swift:110-158`
- **What:** The Home ViewModel loads every card and builds a search index to count categories and tags.
- **Why:** This work runs through a `@MainActor` ViewModel and grows with every synced language.
- **Action:** Move aggregate counts into SQL or a background worker and scope them to the active language.
- **Severity:** Medium

### 7.3 Expansion collection overview rebuilds summaries repeatedly during ownership preload
- **Location:** `Features/Collection/CollectionViewModel.swift:146-170`
- **What:** Each completed set ownership task updates `ownershipBySetID`, rebuilds grouped summaries, and reapplies filters.
- **Why:** For large catalogs this can trigger many main-actor recomputations and view updates.
- **Action:** Batch ownership summaries and apply them in fewer main-actor updates, or throttle UI recomputation.
- **Severity:** Low

### 7.4 Search results filter the full loaded catalog on every text mutation
- **Location:** `Features/Search/SearchViewModel.swift:8-18`, `Features/Search/SearchViewModel.swift:97-124`
- **What:** `didSet` on search text and filters immediately recomputes results over all loaded cards.
- **Why:** With large catalogs and multiple languages, typing can cause repeated full-array scans on the main actor.
- **Action:** Debounce query changes or move search filtering into a cancellable background task once catalog size warrants it.
- **Severity:** Low

## 8. SwiftUI / UI

### 8.1 Nested buttons in card detail hero create ambiguous interaction semantics
- **Location:** `Features/CardDetail/Components/CardDetailHeroView.swift:23-47`
- **What:** The card thumbnail is a `Button`, and the favorite heart is another `Button` inside its label.
- **Why:** Nested buttons can produce confusing hit testing and VoiceOver behavior.
- **Action:** Separate the fullscreen tap target and favorite control into sibling controls in the layout.
- **Severity:** Medium

### 8.2 Hardcoded strings remain in several SwiftUI surfaces
- **Location:** `Features/CardDetail/CardDetailView.swift:47-58`, `Features/Collection/Expansion/ExpansionView.swift:47-55`, `Features/Decks/DeckDetail/DeckDetailView.swift:39-40`, `Features/Decks/DeckDetail/DeckDetailView.swift:80-83`, `Features/Home/HomeView.swift:58-174`
- **What:** Production views still contain visible strings outside `L10n`, `Text(verbatim:)`, or formatted technical values.
- **Why:** The repository's localization rule is inconsistently applied and future language support will miss these strings.
- **Action:** Move user-facing labels into feature L10n files; keep diagnostic-only technical strings explicitly verbatim where intentional.
- **Severity:** Low

### 8.3 Raw colors bypass design tokens in production UI
- **Location:** `Features/Decks/DeckDetail/DeckDetailView.swift:52-58`, `Features/Decks/DeckDetail/DeckDetailView.swift:95-150`, `Features/CardDetail/Components/CardDetailHeroView.swift:33-38`, `Features/Collection/Expansion/ExpansionView.swift:124-130`
- **What:** Several UI states use raw SwiftUI colors instead of `PTLColors`.
- **Why:** This can cause inconsistent dark-mode contrast and undermines semantic theming.
- **Action:** Add semantic tokens for success, destructive, warning, overlay, and inverse text states.
- **Severity:** Low

### 8.4 Deck detail loading overlay may obscure list content without context
- **Location:** `Features/Decks/DeckDetail/DeckDetailView.swift:44-49`
- **What:** Loading uses a bare centered `ProgressView` overlay on top of the list.
- **Why:** It provides no label and can be confusing to VoiceOver or users seeing stale deck data underneath.
- **Action:** Add an accessibility label and consider a non-blocking section-level loading row.
- **Severity:** Low

### 8.5 Card detail has a visible placeholder tab for unimplemented deck membership
- **Location:** `Features/CardDetail/CardDetailView.swift:9-21`, `Features/CardDetail/CardDetailView.swift:253-260`
- **What:** The Decks tab always appears but only shows a static "coming soon" placeholder.
- **Why:** It creates a dead user-facing branch and suggests data exists when it does not.
- **Action:** Hide the tab until backed by deck membership data or connect it to the deck repository.
- **Severity:** Low

## 9. Dead code / duplication / refactor

### 9.1 Provider identity and canonicalization logic is duplicated and cross-coupled
- **Location:** `PokeTrainerLabData/Sources/PokeTrainerLabData/DataSources/TCGDex/TCGDexMapper.swift:165-186`, `PokeTrainerLabData/Sources/PokeTrainerLabData/DataSources/Malie/MalieMapper.swift:200-213`
- **What:** Both provider mappers construct identity fields, and Malie calls `TCGDexMapper.normalizeCanonical`.
- **Why:** A provider-specific mapper owns shared identity behavior, so future canonicalization changes can affect the wrong boundary.
- **Action:** Extract provider-neutral identity and canonicalization helpers in the Data package.
- **Severity:** Medium

### 9.2 TCGDex batch fetch loops repeat with different failure policies
- **Location:** `PokeTrainerLabData/Sources/PokeTrainerLabData/DataSources/TCGDex/TCGDexCardDataSource.swift:91-159`, `PokeTrainerLabData/Sources/PokeTrainerLabData/DataSources/TCGDex/TCGDexCardDataSource.swift:252-288`
- **What:** Series-detail, set-detail, and card-detail fetches repeat chunked concurrent fetch/decode loops.
- **Why:** The copies differ mainly by DTO type and whether errors are swallowed, which makes partial-failure policy hard to reason about.
- **Action:** Extract a typed batch fetch helper with explicit best-effort versus required-detail behavior.
- **Severity:** Medium

### 9.3 Fallback analysis is implemented in several CLI paths
- **Location:** `PokeTrainerLabData/Sources/PokeTrainerDataCLI/Validation/DataQualityValidator.swift:217-302`, `PokeTrainerLabData/Sources/PokeTrainerDataCLI/Commands/CompareLanguageCommand.swift:47-101`, `PokeTrainerLabData/Sources/PokeTrainerDataCLI/Commands/ReportResolvedCommand.swift:66-118`
- **What:** Missing-localized-rules fallback classification exists in validator, comparison, and resolved-report commands.
- **Why:** The commands can drift and report different fallback availability for the same database.
- **Action:** Extract a shared fallback classifier and let each command format the result differently.
- **Severity:** Medium

### 9.4 `ExpansionViewModel` owns too many behaviors
- **Location:** `Features/Collection/Expansion/ExpansionViewModel.swift:116-164`, `Features/Collection/Expansion/ExpansionViewModel.swift:214-250`, `Features/Collection/Expansion/ExpansionViewModel.swift:288-356`
- **What:** One ViewModel handles loading, on-demand sync, bulk ownership mutation, filtering, sorting, summary rebuilding, and preference persistence.
- **Why:** This increases regression risk and makes focused tests harder to write.
- **Action:** Extract loading/sync and presentation derivation into smaller collaborators while keeping observable state in the ViewModel.
- **Severity:** Medium

### 9.5 Mapper string and enum helpers are duplicated
- **Location:** `PokeTrainerLabData/Sources/PokeTrainerLabData/DataSources/TCGDex/TCGDexMapper.swift:190-197`, `PokeTrainerLabData/Sources/PokeTrainerLabData/DataSources/Malie/MalieMapper.swift:255-262`, `PokeTrainerLabData/Sources/PokeTrainerLabData/DataSources/TCGDex/TCGDexMapper.swift:338-345`, `PokeTrainerLabData/Sources/PokeTrainerLabData/DataSources/Malie/MalieMapper.swift:342-347`
- **What:** Card-type resolution and trimmed-non-empty string helpers are repeated across provider files.
- **Why:** Small normalization changes must be applied in multiple places.
- **Action:** Move provider-neutral normalization helpers into a shared internal mapper support file.
- **Severity:** Low

### 9.6 Malie data source is implemented but not selected by app or CLI composition
- **Location:** `PokeTrainerLabData/Sources/PokeTrainerLabData/DataSources/Malie/MalieCardDataSource.swift:11-28`, `App/AppDependencyContainer.swift:46-80`
- **What:** `MalieCardDataSource` exists and is tested, but app composition instantiates TCGDex.
- **Why:** The provider is neither dead nor selectable, so it may drift without production exercise.
- **Action:** Either add explicit provider selection or document Malie as an experimental/offline provider.
- **Severity:** Low

### 9.7 `CardDetailView` remains a partial component extraction
- **Location:** `Features/CardDetail/CardDetailView.swift:116-222`, `Features/CardDetail/CardDetailView.swift:226-262`
- **What:** The file still owns stats rendering, rule-section wrapping, variants rendering, and placeholder deck UI despite having a component folder.
- **Why:** It is harder to scan and test than neighboring decomposed components.
- **Action:** Move info-tab and variants-tab content into focused components.
- **Severity:** Low

### 9.8 ASEF analyzer mixes file walking, classification, scoring, and recommendations
- **Location:** `tools/ASEF/Sources/ASEF/RepositoryAnalyzer.swift:45-107`, `tools/ASEF/Sources/ASEF/RepositoryAnalyzer.swift:200-359`
- **What:** `RepositoryAnalyzer` owns marker definitions, ignore rules, traversal, classification, scoring, and recommendations.
- **Why:** Adding a scoring rule or file category changes the same central type.
- **Action:** Split file collection, classification, and score building while keeping the standalone SwiftPM package boundary.
- **Severity:** Low

## 10. Cross-cutting recommendations

### 10.1 Make partial-sync policy explicit
- **Location:** `PokeTrainerLabData/Sources/PokeTrainerLabData/DataSources/TCGDex/TCGDexCardDataSource.swift:108-119`, `PokeTrainerLabData/Sources/PokeTrainerLabData/Sync/SyncOrchestrator.swift:128-167`
- **What:** Some upstream misses are best-effort while others should block sync, but the distinction is implicit.
- **Why:** Users need to trust collection and deck-gap data during events; silent partial data is worse than a retryable error.
- **Action:** Define required coverage thresholds and report partial syncs in `SyncResult`.
- **Severity:** Medium

### 10.2 Add language-scoped repository and diagnostics APIs
- **Location:** `PokeTrainerLabDomain/Sources/PokeTrainerLabDomain/Repositories/CardRepository.swift:3-12`, `Features/Home/HomeViewModel.swift:80-101`
- **What:** Some callers need all cards, while dashboards and language-specific surfaces need only the active language.
- **Why:** Using `cards()` everywhere creates both performance and correctness risks.
- **Action:** Add language-scoped card and aggregate APIs, then migrate Home and diagnostics first.
- **Severity:** Medium

### 10.3 Keep provider-neutral identity helpers out of provider mappers
- **Location:** `PokeTrainerLabData/Sources/PokeTrainerLabData/DataSources/TCGDex/TCGDexMapper.swift:165-186`, `PokeTrainerLabData/Sources/PokeTrainerLabData/DataSources/Malie/MalieMapper.swift:200-213`
- **What:** Identity invariants are central to deck validation and ownership, but helper ownership is provider-specific.
- **Why:** Cross-provider identity drift can break deck limits and collection gap analysis.
- **Action:** Create a small identity support layer with focused mapper tests.
- **Severity:** Medium

### 10.4 Treat custom lint rules as architecture checks
- **Location:** `Docs/agents/swiftui-patterns.md:38-83`, `Features/Collection/Expansion/ExpansionView.swift:47-55`
- **What:** The codebase documents no hardcoded strings, no raw colors, and `CachedAsyncImage`, but several UI files still violate string/color guidance.
- **Why:** These rules protect localization, theme consistency, and cache behavior.
- **Action:** Add a narrow cleanup pass for the highest-traffic views and keep future feature work on the documented pattern.
- **Severity:** Low

### 10.5 Keep audit/tooling debt isolated from app feature changes
- **Location:** `tools/ASEF/Sources/ASEF/RepositoryAnalyzer.swift:45-107`, `AIEngineering/README.md`
- **What:** ASEF and AI workflow tooling are useful but separate from app architecture.
- **Why:** Mixing analyzer refactors into feature work would expand review scope.
- **Action:** Track ASEF refactors as separate tooling tasks under `tools/ASEF`.
- **Severity:** Low

## 11. What was NOT audited

- Deep algorithmic correctness of every Pokemon TCG rule interaction was not audited.
- Third-party internals, including GRDB source in package checkouts, were not audited.
- Generated Xcode project internals were not audited beyond using the project for the build.
- Runtime profiling with Instruments was not performed.
- Network behavior against live TCGDex or Malie endpoints was not exercised during this audit.
- Full test coverage adequacy was not audited; tests were read selectively for context.
- Localization wording quality and translation completeness were not audited.
- App Store privacy, entitlements, and release signing settings were not audited.

## 12. Verification

- **Build ground truth** - Ran `xcodebuild -project PokeTrainerLab.xcodeproj -scheme PokeTrainerLab -configuration Debug build CODE_SIGNING_ALLOWED=NO -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.4.1'`; build succeeded and surfaced no project Swift warnings in the captured output.
- **§5.1** - Opened `PokeTrainerLabData/Sources/PokeTrainerLabData/DataSources/TCGDex/TCGDexCardDataSource.swift`, lines 108-119, 143-154, 197-207, and 269-278. Confirmed detail fetch/decode failures return nil and missing card details are dropped from mapped output.
- **§5.2** - Opened `PokeTrainerLabData/Sources/PokeTrainerLabData/Persistence/AppDatabase+Migrations.swift`, lines 56-60, and `PokeTrainerLabData/Sources/PokeTrainerLabData/Persistence/Repositories.swift`, lines 94-104. Confirmed storage uses composite `(id, language)` while lookup filters only `id`.
- **§5.3** - Opened `Features/Settings/UserProfileViewModel.swift`, lines 41-48 and 68-82. Confirmed downloaded language discovery uses card rows, while language selection syncs metadata only.
- **§5.4** - Opened `PokeTrainerLabData/Sources/PokeTrainerLabData/Persistence/RecordMappers.swift`, line 79, and `PokeTrainerLabData/Sources/PokeTrainerDataCLI/Validation/DataQualityValidator.swift`, lines 148-167 and 187-203. Confirmed raw persisted values and validator comparisons use inconsistent casing.
- **§5.5** - Opened `Features/Home/HomeViewModel.swift`, lines 80-101 and 110-140, plus `Features/Home/HomeView.swift`, lines 60-63. Confirmed full-catalog cards drive counts labelled as current-language.
- **§3.1** - Opened `App/BackgroundCardSyncCoordinator.swift`, lines 37-70, and `Features/Collection/CollectionViewModel.swift`, lines 46-72. Confirmed mutable task handles use `nonisolated(unsafe)` in `@MainActor` observable types.
- **§3.2** - Opened `PokeTrainerLabData/Sources/PokeTrainerLabData/Infrastructure/ExpansionMetadata/FileExpansionMetadataCacheStore.swift`, lines 4-8 and 41-73. Confirmed unchecked sendability and shared file/encoder/decoder helpers.
- **§7.1** - Opened `Data/ImageCache/ImageDiskCache.swift`, lines 20-29, and `DesignSystem/Components/Core/CachedAsyncImage.swift`, lines 40-72. Confirmed raw `URLSession.data(from:)` image fetches and no in-flight coalescing.
- **§8.1** - Opened `Features/CardDetail/Components/CardDetailHeroView.swift`, lines 23-47. Confirmed nested `Button` controls.
