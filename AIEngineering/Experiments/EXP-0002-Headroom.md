# EXP-0002: Headroom

## Problem

Agent sessions can waste context on long command outputs: `xcodebuild`, `swift test`, `swiftlint`, broad `rg`, and large file reads.

The useful signal is often a few failing lines, warnings, summaries, or file references. Long raw output can bury that signal.

## Difference From CodeGraph

CodeGraph helps navigate code semantically. It answers questions about symbols, callers, callees, and dependency paths.

Headroom compresses content before it reaches the model. It is about reducing token volume from logs, search output, JSON, diffs, prose, and long conversations.

CodeGraph decides what to inspect. Headroom may compress what was inspected.

## When It Is Useful

Headroom may be useful for:

- long `xcodebuild test` logs
- package `swift test` output
- repeated SwiftLint output
- broad `rg` results
- long diffs or generated reports
- multi-turn debugging sessions where tool output accumulates

The strongest candidate is log compression, not source-code compression.

## Risks

- Compression can hide a diagnostic detail needed to fix a bug.
- Proxy layers make failures harder to reason about.
- MCP or proxy config can become hidden local state.
- Retrieval of originals helps only if the agent knows to ask for it.
- Exact source-code review should not depend on compressed content.

## Decision

Do not integrate Headroom into the repo now.

Keep it as opt-in local experimentation only:

- no Makefile target
- no repo install command
- no MCP configuration
- no proxy requirement
- no generated cache committed

## Next Benchmarks

- Compare raw vs compressed `make test` failure output.
- Verify line numbers and failing targets remain visible.
- Check whether SwiftLint serious violations remain discoverable.
- Test whether compressed broad `rg` output still preserves relevant file diversity.
- Measure whether compression saves context without increasing correction cycles.
