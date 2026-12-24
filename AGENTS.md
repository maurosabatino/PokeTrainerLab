# AGENTS.md

Operational guidance for Codex, Claude Code, and other AI agents working on PokeTrainerLab. The code is the source of truth; this file explains how to approach it safely.

## Product Vision

Poké TrainerLab is a personal and competitive Pokémon TCG tool. It helps a player manage their card pool, understand what they own, identify what is missing for decks, compare sets, and make fast decisions during league nights, prerelease events, purchases, and trades.

The product is not primarily about collection value or market speculation. Competitive usefulness comes first: playable cards, deck requirements, ownership gaps, set coverage, search, and deck-building support.

## Reference Docs

Load these only when the task touches the domain. Each file is intended to be self-contained.

- `Docs/agents/file-map.yml` - concept-to-file lookup table and full file tree by module. Start here for "where is X".
- `Docs/agents/repo-map.md` - minimal token-efficient repository map and common lookup paths.
- `Docs/agents/architecture.md` - SPM package layout, DI container, `AppEnvironment`, `UserProfile`.
- `Docs/agents/grdb-schema.md` - tables, columns, indexes, migration rule.
- `Docs/agents/sync-pipeline.md` - `SyncOrchestrator`, `CardDataSource`, language switch.
- `Docs/agents/image-cache.md` - `ImagePipeline`, `CachedAsyncImage`, prefetch.
- `Docs/agents/card-identity.md` - `variantID`, `functionalCardID`, `deckLimitID`, `localizedNameKey`, `archetypeID`, energy handling.
- `Docs/agents/swiftui-patterns.md` - `@Observable` ViewModel, concurrency, L10n, colors, images.
- `Docs/agents/error-logging.md` - typed errors, ViewModel `errorMessage`, `AppLogger`.
- `Docs/agents/testing.md` - `AppDatabase.inMemory()`, `TestCardFactory`, coverage targets.
- `Docs/agents/templates/` - drop-in skeletons for new ViewModel, UseCase, and UseCase tests.
- `Docs/README.md` - lightweight agent-ready documentation index.

## Directory Map

```text
PokeTrainerLabDomain/  SPM package: pure business logic, models, repositories, use cases, services
PokeTrainerLabData/    SPM package: GRDB persistence, Malie and TCGDex data sources, sync, infrastructure
App/                   @main entry, dependency container, RootView, app-level L10n namespace
Features/              SwiftUI screens; each feature owns View, ViewModel, and L10n files
PokeTrainerLabDesignSystem/ SPM package: tokens and reusable UI components, including CachedAsyncImage
Data/                  App-only infrastructure outside packages: image cache, preferences, logging
Domain/                App-only protocol leftovers and extension points
Resources/             Assets, Localizable.xcstrings, mock data, preview content
Tests/                 App-level integration tests; most package tests live beside their packages
Docs/agents/           Detailed agent references, loaded on demand
Docs/                  Canonical documentation root, including product, architecture, task, and ADR docs
```

Dependency flow: `App -> Features -> PokeTrainerLabDomain <- PokeTrainerLabData`. Use constructor injection. Do not introduce singletons.

## Native SwiftUI and Liquid Glass

Always prefer native SwiftUI components that support Liquid Glass:
`NavigationStack`, `TabView`, `.toolbar` with `ToolbarItem`, `List`,
`Form`, `.searchable`, sheets and menus. Do not rebuild navigation bars,
tab bars, toolbars or search fields as custom views, and do not stack a
custom bar over a native one. One navigation bar per screen: inline title
everywhere, search and profile as plain symbols in `.topBarTrailing`,
secondary actions in an overflow `Menu`. Each toolbar action is its own
`ToolbarItem`, separated by `ToolbarSpacer(.fixed)` so Liquid Glass
renders separate buttons, never one grouped pill (`ToolbarItemGroup` /
`HStack` inside an item are banned in toolbars); no custom background,
frame or badge bubble on toolbar icons. Main tabs show at most
search + avatar + overflow: layout/sort/scan/import live in the overflow
menu (`AppOverflowMenu`, `PTLLayoutPicker`). Floating
overlays use `ptlGlassSurface()` / `ptlProminentButtonStyle()` from the
DesignSystem: Liquid Glass on iOS 26+, material / bordered-prominent
Latest-iOS-only personal app: deployment target tracks the newest iOS (currently 27.0, SDK 27.3); no minimum-version or availability fallbacks. Studio pulito tokens still
govern content cards, colors and typography.

## Commands

```bash
make setup        # first-time setup: install tools, generate project, open Xcode
make generate     # regenerate Xcode project after project.yml changes
make lint         # run SwiftLint
make test         # run the PokeTrainerLab Xcode test scheme
make devices      # list paired physical devices and their identifiers
make release      # build the Release configuration for a physical device
make release-install DEVICE_ID=<id>  # build Release and install on device
make release-run DEVICE_ID=<id>      # build Release, install and launch
make format       # run SwiftFormat over app, packages, and tests
make agent-check  # verify agent-ready documentation and repository structure
make agent-index  # optional CodeGraph local index, requires codegraph on PATH
make open         # open the generated Xcode project
make clean        # remove generated project and derived data
```

Performance is judged only on the optimized build: install on device with
`make release-run DEVICE_ID=<id>` (identifier from `make devices`) and never
treat Debug scroll or launch timings as representative.

Tests usually run from Xcode with `Cmd+U`, or with:

```bash
xcodebuild test -scheme PokeTrainerLab CODE_SIGNING_ALLOWED=NO \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.4.1'
```

## Optional Code Graph Indexing

`make agent-index` is an optional spike for CodeGraph. It requires `codegraph` to be installed manually and creates local `.codegraph/` state, which is ignored by git. Do not run `codegraph install`, configure MCP, or make CodeGraph required unless the user explicitly asks. See `Docs/architecture/codegraph-spike.md`.

## AI Engineering Lab

`AIEngineering/README.md` documents token-efficiency experiments and agent workflow methodology. Read it only for tasks about agent workflow, token-efficiency, tool evaluation, or repository methodology.

## Architecture Principles

- Follow the feature slice: Domain model -> Repository protocol -> Repository implementation -> ViewModel -> View -> Preview -> Tests.
- Keep domain logic in `PokeTrainerLabDomain` or the appropriate domain layer, not inside SwiftUI views.
- Put persistence, network, file-system, and dataset details behind repository protocols.
- Use mock repositories for previews, tests, and early feature work.
- Inject dependencies through constructors and dependency containers.
- Keep features vertically understandable: an agent should be able to inspect one feature folder and identify its ViewModel, View, localization, preview data, and tests.
- Prefer small, verifiable, atomic changes over broad refactors.
- Do not change application architecture as part of documentation or readiness work.

## Development Rules

### GitHub Flow (from consolidated personal release 1.0.0)

- `main` is the stable, tested, releasable trunk. After consolidating the
  existing pre-release work, create short-lived `feature/<topic>`, `fix/<topic>`
  or `chore/<topic>` branches from up-to-date `main`. Do not develop
  directly on `main` or maintain a long-running roadmap branch.
- Commit small verified milestones with Conventional Commits and push the
  working branch. Open one scoped PR targeting `main`; record validation
  and known pre-existing failures. Merge only after the release/test gate.
- Use Semantic Versioning and annotated `vMAJOR.MINOR.PATCH` tags on the
  verified release commit; do not move an existing published tag. Increment
  the build number for an installed release, verifying app and widget.
- After merge, check that the branch has no commits outside `main`, close
  the consolidated PR as merged, and remove only fully integrated branches.
  Never delete unmerged work, rewrite history, force-push or remove release tags.
- Keep existing in-progress work in its current checkout through a milestone.
  For parallel work coordinate before switching the shared checkout; avoid
  temporary clones. A user may explicitly choose a different branch.

- Work directly in Mauro's existing repository checkout and the agreed branch. Never create or edit source in temporary folders or ephemeral clones. Generated build/test outputs belong only in the repository's ignored output directories.
- Every completed development milestone must be committed and pushed to the agreed branch. Verify the local commit, the remote branch SHA and a clean scoped working tree before calling it done. Commit and push verified partial milestones during longer work; do not allow days of unpublished changes to accumulate. Never force-push or include unrelated user changes. If push is blocked or the branch diverges, report the exact blocker rather than claiming completion.
- All data repairs, generators and migrations must be deterministic and executable without an LLM. Preserve versioned source inputs/provenance, identity checks and automated validation; no hardcoded ad-hoc fixes for individual cards.

- Before editing, inspect the relevant files and nearby patterns. Use `Docs/agents/file-map.yml` when locating behavior.
- Preserve user changes in the working tree. Do not revert unrelated modifications.
- Avoid hardcoded data in Views. Views should render state from ViewModels, preview fixtures, or injected mock repositories.
- Keep mock data close to previews/tests or in established mock data locations.
- Use repository protocols plus mock repositories when introducing a new data dependency.
- Every new feature should include at least the minimum slice: model/protocol/mock, ViewModel, View, Preview, and test.
- Do not introduce external dependencies without explicit approval.
- Do not install or configure codegraph, MCP, or new agent tooling unless explicitly requested.
- Do not add new GRDB migrations or modify released migrations unless the user explicitly asks. If the current project uses a DEBUG-only evolving migration block, follow the documented local rule.

## Swift And SwiftUI Rules

- No `AsyncImage`; use `CachedAsyncImage` from `PokeTrainerLabDesignSystem`.
- No `ObservableObject` or `@Published`; use `@Observable @MainActor final class` ViewModels.
- No hardcoded `Text("...")` with 3 or more characters; use `L10n.*`, `Text(verbatim:)`, or formatted values such as `Text(count, format: .number)`.
- No `print()`; use injected `AppLogger`.
- No `fatalError`, `try!`, or force casts in non-test code.
- No raw colors; use `PTLColors.*` tokens. Do not use `.black`, `.white`, or raw RGB in production UI.
- No `.onAppear { Task { } }`; use `.task { }` so SwiftUI can cancel work automatically.
- Loading is a shimmer skeleton, never a full-screen/section spinner: use `PTLShimmer` /
  `.ptlShimmer()`, `PTLSkeletonCard`, `PTLCardSkeletonGrid`, or `PTLStateView` `.loading`
  (static under Reduce Motion). Skeleton only while there is no content yet; a refresh
  keeps loaded content on screen. The only `ProgressView` exceptions are determinate
  progress (real fraction) and small inline action progress (`PTLInlineLoadingText`,
  a button/row busy indicator).
- Keep ViewModels responsible for loading, actions, state, and `errorMessage: String?`.
- Log errors before swallowing them.
- Keep line length at or below the SwiftLint thresholds: 140 warning, 180 error.

## Testing Rules

- Add focused tests for new domain/use-case behavior and repository mapping logic.
- Use `AppDatabase.inMemory()` for persistence tests.
- Use `TestCardFactory` and established fixtures where available.
- For a new feature, include at least a minimal test for the ViewModel or use case.
- Keep tests deterministic: no live network, no real user data, no clock-sensitive assertions without injection.
- Prefer package-level tests for package behavior and app-level tests only for integration boundaries.

## XcodeGen Rules

- `project.yml` is the source for the generated Xcode project.
- Run `make generate` after every `project.yml` edit.
- Do not manually edit generated `.xcodeproj` files for persistent project configuration.
- Keep new files in the correct groups and targets through `project.yml` when needed.

## SwiftLint And SwiftFormat Rules

- Run `make lint` before closing a task whenever feasible.
- `make lint` can currently fail because of pre-existing technical debt in Swift files. Agent-ready documentation patches must report that state; do not hide it by editing unrelated app or test code.
- Run `make format` when edits touch Swift formatting broadly or when lint indicates style drift.
- Do not silence lint rules locally unless there is a narrow, documented reason.
- Treat custom rules such as hardcoded strings and bare prints as architectural rules, not style preferences.

## Task Workflow

1. Read the user request and identify the smallest safe change.
2. Check `git status --short` and avoid touching unrelated changes.
3. Locate files with `rg`/`rg --files`; use `Docs/agents/file-map.yml` for unfamiliar areas.
4. Read the relevant source, tests, docs, and local patterns before editing.
5. Plan the feature slice if code changes are needed: Domain -> Repository -> Mock -> ViewModel -> View -> Preview -> Test.
6. Make small, focused edits.
7. Run the narrowest useful verification first, then broader checks when feasible.
8. Report files changed, verification results, and any commands that could not run.

## Before Modifying Code

- Confirm whether the request is documentation-only, app code, package code, or project configuration.
- Identify the owning module and existing conventions.
- Check for existing protocols, mocks, factories, L10n entries, and previews.
- Read the relevant tests or fixtures.
- For database work, read `Docs/agents/grdb-schema.md` before editing schema or records.
- For SwiftUI work, read `Docs/agents/swiftui-patterns.md` before editing ViewModels or Views.

## After Each Modification

- Verify no banned patterns were introduced.
- Verify Views do not own hardcoded feature data.
- Verify new data dependencies go through protocols and mocks.
- Run `make agent-check` for agent-readiness changes.
- Run `make generate` if `project.yml` changed.
- Run `make lint` before closing a task when the toolchain is available.
- If lint fails on files outside the patch, report the existing violations instead of folding unrelated cleanup into the task.
- Run the relevant tests. For broad changes, use the full Xcode test command.

## Definition Of Done

- Build green, or any build limitation clearly reported.
- Zero new SwiftLint warnings.
- No hardcoded strings or banned SwiftUI patterns.
- ViewModels use `@Observable @MainActor final class`.
- Images use `CachedAsyncImage`.
- Errors are logged and surfaced consistently.
- New domain/use-case behavior has focused tests.
- `make generate` was run if `project.yml` changed.
- `make agent-check` passes after readiness/documentation changes.

## graphify

This project has a knowledge graph at graphify-out/ with god nodes, community structure, and cross-file relationships.

When the user types `/graphify`, use the installed graphify skill or instructions before doing anything else.

Rules:
- For codebase questions, first run `graphify query "<question>"` when graphify-out/graph.json exists. Use `graphify path "<A>" "<B>"` for relationships and `graphify explain "<concept>"` for focused concepts. These return a scoped subgraph, usually much smaller than GRAPH_REPORT.md or raw grep output.
- Dirty graphify-out/ files are expected after hooks or incremental updates; dirty graph files are not a reason to skip graphify. Only skip graphify if the task is about stale or incorrect graph output, or the user explicitly says not to use it.
- If graphify-out/wiki/index.md exists, use it for broad navigation instead of raw source browsing.
- Read graphify-out/GRAPH_REPORT.md only for broad architecture review or when query/path/explain do not surface enough context.
- After modifying code, run `graphify update .` to keep the graph current (AST-only, no API cost).
