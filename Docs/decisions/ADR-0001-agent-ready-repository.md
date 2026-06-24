# ADR-0001: Agent-Ready Repository

## Status

Accepted

## Context

PokeTrainerLab is expected to evolve through many small product and architecture changes: card pool management, ownership, sets, search, card details, deck building, local persistence, real datasets, and future sync.

The project will be maintained with help from AI coding agents such as Codex and Claude Code. Agents work best when the repository has clear boundaries, repeatable commands, explicit conventions, and small vertical implementation patterns.

Without explicit guidance, agents are more likely to:

- put hardcoded data directly in SwiftUI Views
- skip repository protocols and mocks
- make broad refactors instead of small slices
- miss XcodeGen regeneration requirements
- introduce architecture drift between domain, data, and UI layers
- overlook lint, formatting, localization, and preview expectations

## Decision

Make the repository agent-ready by adding and maintaining:

- `AGENTS.md` as the full operating guide for AI agents
- `CLAUDE.md` as a short command-focused guide
- `Docs/` as a concise documentation index for product, architecture, tasks, and decisions
- an explicit feature-slice rule: Domain model -> Repository protocol -> Repository implementation/mock -> ViewModel -> View -> Preview -> Tests
- a repository readiness check script exposed through `make agent-check`

This readiness layer is documentation and workflow only. It should not require application code changes, new dependencies, codegraph installation, or MCP configuration.

## Consequences

Agents have a clear starting point before editing code. They can find commands, architecture rules, and feature expectations without inferring everything from source files.

Feature work should become easier to review because each change can be checked against a consistent vertical slice and repository protocol boundary.

The repository gains one additional maintenance responsibility: when architecture or commands change, `AGENTS.md`, `CLAUDE.md`, and `Docs/` should be updated in the same change.

## Guardrails

- Keep guidance concrete and repository-specific.
- Prefer small, verifiable, atomic changes.
- Do not introduce external dependencies for agent readiness.
- Do not modify released migrations unless explicitly requested.
- Keep generated project configuration controlled by XcodeGen.
