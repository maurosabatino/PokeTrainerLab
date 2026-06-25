# AI Engineering Maturity Model

This model describes repository readiness for token-efficient agent work. Levels are cumulative: each level keeps the useful capabilities below it.

## Level 0: Traditional Repository

Description: The repository is usable by humans but has no specific affordances for AI agents.

Minimum capabilities:

- build/test commands exist somewhere
- source code is organized enough for humans
- tests may or may not be easy to run

Verifiable evidence:

- agent must rely on broad `ls`, `find`, and repeated file reads
- no stable agent entry point
- no documented workflow for safe edits

## Level 1: AI Ready Repository

Description: Agents have a clear starting point and basic guardrails.

Minimum capabilities:

- `AGENTS.md` and/or `CLAUDE.md`
- known build, test, lint, and generate commands
- hard rules for architecture, tests, and generated files
- basic docs index

Verifiable evidence:

- `make agent-check` passes
- an agent can start without reading the whole repo
- known dirty worktree handling is documented

## Level 2: Token-Efficient Repository

Description: The repo actively reduces unnecessary context consumption.

Minimum capabilities:

- context-on-demand guidance
- lazy documentation index
- token-efficient agent playbook
- explicit "do not read" paths for generated/cached output

Verifiable evidence:

- agents start with maps, semantic queries, or focused `rg`
- broad source reads are treated as a smell
- long logs are summarized before being discussed

## Level 3: Semantic Repository

Description: Agents can navigate by meaning, symbols, and dependency paths.

Minimum capabilities:

- optional semantic navigation tool evaluated
- source-of-truth docs identify when to use semantic navigation
- symbol/call-path workflows documented

Verifiable evidence:

- a real task used semantic navigation to find a behavioral issue
- tool remains optional and does not break normal workflow
- exact source is still read before code edits

## Level 4: Knowledge Repository

Description: The repository stores durable, curated knowledge about architecture and decisions.

Minimum capabilities:

- architecture docs answer concrete questions
- ADRs only for expensive decisions
- experiments have outcomes and follow-up benchmarks

Verifiable evidence:

- docs reduce repeated discovery
- outdated or generic docs are removed or revised
- decisions link to observed repo behavior

## Level 5: Memory Repository

Description: The repo can preserve useful lessons across sessions without flooding context.

Minimum capabilities:

- memory or notes are scoped and searchable
- failure learnings are concise
- stale memory is treated as suspect until verified

Verifiable evidence:

- previous findings can be recovered without reading full transcripts
- agents cite or verify memory-derived claims
- memory is not used as a replacement for source inspection

## Level 6: Agentic Workflow Repository

Description: Repeated agent tasks have reliable, documented workflows.

Minimum capabilities:

- playbooks for common workflows
- optional tools have clear failure modes
- verification sequences are explicit
- generated outputs are ignored or kept local

Verifiable evidence:

- agents can perform common changes with predictable steps
- failures are reported with concise command evidence
- no hidden mandatory local toolchain beyond documented project tools

## Level 7: Self-Improving Repository

Description: The repo can improve agent workflows from measured failures and successful interventions.

Minimum capabilities:

- experiments become decisions or are retired
- repeated failures produce small workflow updates
- token and output quality are periodically reviewed

Verifiable evidence:

- lab docs change because of evidence, not enthusiasm
- new tools remain behind opt-in gates until proven
- workflow improvements reduce repeated agent mistakes
