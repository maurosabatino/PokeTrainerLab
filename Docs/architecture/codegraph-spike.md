# CodeGraph Spike

This is a non-invasive spike for evaluating [CodeGraph](https://github.com/colbymchenry/codegraph) in PokeTrainerLab. It is optional and must not become a build, test, lint, or PR requirement until the team explicitly decides to adopt it.

## What CodeGraph Provides

CodeGraph builds a local semantic knowledge graph for a repository. The upstream README describes it as a local index that can be used by agents such as Claude Code, Codex, Cursor, Gemini, and others to answer structural questions with fewer file reads and fewer discovery tool calls.

The relevant upstream behavior for this repo:

- install is separate from indexing
- `codegraph init` creates a per-project `.codegraph/` directory
- the index is local and backed by SQLite under `.codegraph/`
- MCP integration is available, but not required for this spike
- the MCP server exposes `codegraph_explore`
- Swift is listed among validated ecosystems in the upstream README

## Recommended Spike Mode

Use the CLI only:

```bash
make agent-index
```

The local script checks whether `codegraph` is already installed. If it is missing, it exits with a clear message and does not install anything.

Do not use the installer flow as part of this repository spike:

- no global install from this repo
- no mandatory MCP config
- no committed agent config changes
- no committed `.codegraph/` database or cache

## Why Not Docker

The upstream README emphasizes the CLI and MCP flow. Docker is not needed for this lightweight evaluation, and adding it would introduce more local setup than this spike needs.

## Why Not Mandatory MCP

MCP is useful after the team decides CodeGraph is worth adopting. For now, this repo should only provide a documented, local index command. Agents can continue using normal repository navigation when CodeGraph is not installed or when `.codegraph/` is absent.

## Local Workflow

1. Install CodeGraph manually if you want to evaluate it. Follow upstream instructions outside this patch.
2. Run:

   ```bash
   make agent-index
   ```

3. Confirm a local `.codegraph/` directory exists.
4. Ask an agent structural questions and compare the experience with normal `rg`/file reading.
5. Remove local state when done:

   ```bash
   codegraph uninit
   ```

   Or delete `.codegraph/` manually.

## Evaluation Questions

- Does CodeGraph improve navigation across `Features/`, `PokeTrainerLabDomain/`, and `PokeTrainerLabData/`?
- Does it correctly surface Swift symbols, ViewModels, repository protocols, and implementations?
- Does it help with card identity, sync, persistence, and image cache questions better than `rg` plus `Docs/agents/`?
- Does it avoid stale or misleading context after edits?
- Is MCP worth configuring later, or is the CLI enough?

## Adoption Criteria

Consider adopting CodeGraph more formally only if:

- indexing is reliable on this Swift/XcodeGen repository
- it does not slow normal development
- generated `.codegraph/` state stays local
- agent answers improve on real architecture and feature tasks
- MCP setup can remain opt-in or clearly documented

## Guardrails

- Do not commit `.codegraph/`.
- Do not make CodeGraph required for build, test, lint, or generate.
- Do not run `codegraph install` from Makefile or repo scripts.
- Do not modify application code for this spike.
- Keep `Docs/agents/` as the authoritative hand-written agent reference.
