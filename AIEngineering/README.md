# AI Engineering Lab

This directory is a small lab for improving how AI agents work inside PokeTrainerLab.

PokeTrainerLab remains the product: an iOS SwiftUI app for competitive Pokemon TCG card ownership, sets, decks, search, and deck-building workflows. The AI Engineering Lab is not product documentation and is not app architecture. It is where we evaluate repository methods, token-efficiency practices, agent workflows, and optional tools before they become part of normal development.

## Purpose

- Reduce wasted context and unnecessary repository reads.
- Keep agent guidance small, explicit, and task-driven.
- Evaluate tools with real PokeTrainerLab tasks, not hype.
- Capture decisions only when they prevent repeated expensive rediscovery.

## Rules

- Documentation is a cache, not the product.
- Source code remains the source of truth.
- Use context on demand: read the smallest useful artifact first.
- No tool enters the stable workflow without an experiment and a decision.
- Optional tools stay optional until proven on this repo.

## Main Documents

- [Manifesto](MANIFESTO.md) - operating principles for token-efficient agent work.
- [Maturity Model](MATURITY_MODEL.md) - repository maturity levels from traditional to self-improving.
- [Experiments](Experiments/README.md) - experiment format and current lab results.
- [Token-Efficient Agent Workflow](Playbooks/TOKEN_EFFICIENT_AGENT_WORKFLOW.md) - practical workflow for agents.
- ASEF CLI: `Tools/ASEF` - local repository report for agentic/token-efficiency signals.

## Related Repo Docs

- [AGENTS.md](../AGENTS.md) - full repository rules for Codex and other agents.
- [CLAUDE.md](../CLAUDE.md) - short operational guide.
- [Docs/README.md](../Docs/README.md) - product and architecture documentation index.
- [CodeGraph spike](../Docs/architecture/codegraph-spike.md) - optional semantic navigation evaluation.
- [Headroom spike](../Docs/architecture/headroom-spike.md) - optional context compression evaluation.
