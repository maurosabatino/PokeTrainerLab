# CLAUDE.md

Guidance for Claude Code in this repo. The code is the source of truth — this file just orients you.

## Reference docs (load on demand)

Read only when the task touches the domain. Each is self-contained.

- `Docs/agents/file-map.yml` — concept→file lookup table + full file tree by module. **Start here** for "where is X".
- `Docs/agents/architecture.md` — SPM package layout, DI container, `AppEnvironment`, `UserProfile`
- `Docs/agents/grdb-schema.md` — tables, columns, indexes, migration rule
- `Docs/agents/sync-pipeline.md` — `SyncOrchestrator`, `CardDataSource`, language switch
- `Docs/agents/image-cache.md` — `ImageDiskCache`, `CachedAsyncImage`, prefetch
- `Docs/agents/card-identity.md` — `variantID` / `functionalCardID` / `deckLimitID` / `localizedNameKey` / `archetypeID`, energy handling
- `Docs/agents/swiftui-patterns.md` — `@Observable` ViewModel, concurrency, L10n, colors, images
- `Docs/agents/error-logging.md` — typed errors, ViewModel `errorMessage`, `AppLogger`
- `Docs/agents/testing.md` — `AppDatabase.inMemory()`, `TestCardFactory`, coverage targets
- `Docs/agents/templates/` — drop-in skeletons for new ViewModel / UseCase / UseCase-Test

## Commands

```bash
make setup     # first-time: brew install xcodegen/swiftlint/swiftformat, generate + open
make generate  # regenerate Xcode project after editing project.yml — REQUIRED
make lint      # SwiftLint over all source dirs — run before closing any task
make format    # SwiftFormat over App, DesignSystem, Domain, Data, Features, Tests
make open
make clean
```

Tests: `Cmd+U` in Xcode, or
```bash
xcodebuild test -scheme PokeTrainerLab CODE_SIGNING_ALLOWED=NO \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.4.1'
```

## Directory map

```
PokeTrainerLabDomain/  SPM package — pure business logic (Models, Repositories, UseCases, Services)
PokeTrainerLabData/    SPM package — GRDB persistence, Malie+TCGDex DataSources, Sync, Infrastructure
App/                   @main entry, AppDependencyContainer, RootView, L10n namespace
Features/              SwiftUI screens; each folder owns View + ViewModel + L10n+*.swift
DesignSystem/          Tokens (PTLColors/…), Components (CachedAsyncImage, PTLBadge, …)
Data/                  app-only infra outside the package — ImageCache, Preferences
Domain/                app-only protocol leftover — ExpansionViewPreferencesStore
Resources/             Assets.xcassets, Localizable.xcstrings, MockData (no bundled set catalog)
Tests/                 app-level integration tests (most tests live inside the packages)
Docs/agents/           reference for Claude (load on demand)
```

Dependency flow: `App → Features → PokeTrainerLabDomain ← PokeTrainerLabData`. Constructor injection only — no singletons.

## Hard rules (non-negotiable)

- **No `AsyncImage`** — only `CachedAsyncImage` from `DesignSystem/`.
- **No `ObservableObject` / `@Published`** — only `@Observable @MainActor final class` ViewModels.
- **No hardcoded `Text("...")`** with 3+ chars — use `L10n.*`, `Text(verbatim:)`, or `Text(count, format: .number)`. SwiftLint rule `no_hardcoded_strings`.
- **No `print()`** — use injected `AppLogger`. SwiftLint rule `no_bare_print`.
- **No `fatalError`, `try!`, `force_cast`** in non-test code.
- **No raw colors** — only `PTLColors.*` tokens. Never `.black`/`.white` or raw RGB.
- **No `.onAppear { Task { } }`** — use `.task { }` (auto-cancelled).
- **No new GRDB `registerMigration`** without explicit user request — schema evolves by bumping the existing `v1` block in DEBUG (`eraseDatabaseOnSchemaChange = true`).
- **Always `make generate`** after editing `project.yml`.
- **Always `make lint`** before closing a task.

## Definition of Done

- [ ] Build green, zero new SwiftLint warnings
- [ ] No hardcoded strings; no banned patterns (see Hard rules)
- [ ] Line length ≤ 140 (warning) / ≤ 180 (error)
- [ ] ViewModels: `@Observable @MainActor final class`, errors surfaced as `errorMessage: String?`
- [ ] Concurrency: `.task {}`, no unjustified `Task.detached`
- [ ] Images: `CachedAsyncImage` only
- [ ] Errors logged via `AppLogger` before being swallowed
- [ ] Tests pass (currently 102); new Domain/UseCase code has coverage
- [ ] `make lint` clean; `make generate` run if `project.yml` changed
