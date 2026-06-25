# Token-Efficient Agent Workflow

Use this playbook when working on PokeTrainerLab with an AI agent. The goal is to find the right context with the fewest useful reads.

## Entry Sequence

1. Read `AGENTS.md`.
2. Read `CLAUDE.md` if using Claude Code or a short command reference is enough.
3. Read `AIEngineering/README.md` only when the task is about agent workflow, token-efficiency, tool evaluation, or repository methodology.
4. Use the repo map if present.
5. Use CodeGraph for symbols, callers, callees, and dependency paths.
6. Use focused `rg` searches for exact text and local patterns.
7. Read exact source only before changing code or making claims about implementation.

## Preferred Navigation

Prefer:

- `CodeGraph` for "where is this symbol used?"
- `rg -n "ExactSymbol"` for local confirmation
- targeted file reads around relevant lines
- tests adjacent to the behavior being changed

Avoid:

- opening whole directories
- reading generated projects
- reading large logs without filtering
- reading all docs before knowing the task
- using broad searches when a symbol query is enough

## Do Not Read Unless Explicitly Needed

- `*.xcodeproj`
- `.build/`
- `.swiftpm/`
- `.codegraph/`
- `DerivedData/`
- `build/`
- `*.xcresult`
- generated caches
- full command logs when a summary is enough

## Command Output

Do not paste or reason over huge logs by default.

For long commands, prefer:

- final status
- failing file and line
- failing test name
- first meaningful compiler error
- SwiftLint serious violations before warning noise
- short summary of residual warnings

If a full log is needed, say why and isolate the section.

## Source Reads

Read exact source when:

- modifying code
- reviewing correctness
- checking API contracts
- changing tests
- touching migrations
- verifying generated project behavior

Do not rely on summaries, CodeGraph, or memory alone for code edits.

## Documentation Reads

Documentation is lazy:

- Read `Docs/agents/file-map.yml` when locating unfamiliar behavior.
- Read domain-specific `Docs/agents/*.md` only when the task touches that domain.
- Read AI Engineering docs only for workflow/tooling questions.
- Do not scan all docs as a default first step.

## Tool Policy

- CodeGraph is optional and useful for semantic navigation.
- Headroom is not integrated; treat it as opt-in local experimentation only.
- MCP is not mandatory.
- Optional tools must not block build, test, lint, or generate.

## Reporting

Report:

- files changed
- commands run
- pass/fail status
- concise residual risks
- whether failures are from the patch or pre-existing state

Avoid:

- dumping full logs
- repeating obvious command output
- describing unrelated repo state unless it affects the task
