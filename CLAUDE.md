# CLAUDE.md

Short operational guide for Claude Code, Codex, and other coding agents in PokeTrainerLab.

## Commands

```bash
make setup        # install xcodegen/swiftlint/swiftformat, generate project, open Xcode
make generate     # regenerate PokeTrainerLab.xcodeproj from project.yml
make lint         # run SwiftLint
make test         # run the PokeTrainerLab Xcode test scheme
make format       # run SwiftFormat
make agent-check  # verify agent-ready docs and structure
make agent-index  # optional CodeGraph local index, requires codegraph on PATH
make open         # open the Xcode project
make clean        # remove generated project and DerivedData
```

Build and test:

```bash
xcodebuild build -scheme PokeTrainerLab CODE_SIGNING_ALLOWED=NO \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.4.1'

xcodebuild test -scheme PokeTrainerLab CODE_SIGNING_ALLOWED=NO \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.4.1'
```

Run `make generate` after editing `project.yml`. Do not persist project configuration by manually editing the generated `.xcodeproj`.

## Where To Look

- `AGENTS.md` - full agent rules and workflow.
- `Docs/README.md` - concise product, architecture, task, and ADR index.
- `Docs/agents/repo-map.md` - minimal token-efficient repository map.
- `Docs/agents/file-map.yml` - fastest way to find code by concept.
- `Docs/agents/*.md` - deeper implementation notes for architecture, schema, sync, image cache, SwiftUI, logging, and testing.
- `Docs/01 Product/Product Operating Model.md` - broader product model.
- `Docs/tasks/frontend-roadmap.md` - frontend milestone roadmap.
- `Docs/architecture/codegraph-spike.md` - optional CodeGraph evaluation notes.

## Optional Code Graph Indexing

`make agent-index` runs an optional local CodeGraph spike. It requires `codegraph` to be installed manually and creates local `.codegraph/` state, which must not be committed. CodeGraph and MCP are not required for normal build, test, lint, or PR work.

## Token-Efficient Workflow

For agent workflow or token-efficiency tasks, use `AIEngineering/Playbooks/TOKEN_EFFICIENT_AGENT_WORKFLOW.md`. Prefer CodeGraph for symbol and dependency questions before broad file reads.

## Required Architecture

Every feature should follow this slice:

```text
Domain model -> Repository protocol -> Repository implementation/mock -> ViewModel -> View -> Preview -> Tests
```

Use repository protocols and mock repositories for data dependencies. Keep hardcoded feature data out of Views.

## Quick Rules Before A PR

- Check `git status --short`; do not revert unrelated user changes.
- No `AsyncImage`; use `CachedAsyncImage`.
- No `ObservableObject` or `@Published`; use `@Observable @MainActor final class`.
- No hardcoded `Text("...")` with 3 or more characters; use `L10n.*`, `Text(verbatim:)`, or formatted values.
- No `print()`, `fatalError`, `try!`, force casts, raw colors, or `.onAppear { Task { } }` in production code.
- Do not modify released database migrations unless explicitly requested.
- Run the narrowest useful test, then `make lint`.
- `make lint` may currently fail for pre-existing SwiftLint debt. Report it clearly; do not edit unrelated app or test files just to make an agent-ready patch look green.
- Run `make agent-check` for documentation/readiness changes.
