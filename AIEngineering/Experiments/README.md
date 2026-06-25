# Experiments

Experiments evaluate whether an agent workflow, repository method, or optional tool is worth adopting in PokeTrainerLab.

Experiments are not product tasks. They should be small, reversible, and evidence-driven.

ASEF lives in `Tools/ASEF` and can generate a lightweight repo report to support future experiments.

## Format

Each experiment should answer:

- Problem: what friction are we trying to reduce?
- Hypothesis: what do we expect to improve?
- Setup: what was tried, with which constraints?
- Observations: what happened on real repo tasks?
- Decision: adopt, keep optional, reject, or revisit later.
- Follow-up benchmarks: what would prove or disprove the decision next?

## Rules

- Do not install global tools from repo scripts.
- Do not make optional tools required by build, test, lint, or generate.
- Do not commit generated caches or local agent config.
- Prefer one real PokeTrainerLab task over abstract tool claims.
- Record only useful findings. Avoid transcript dumps.

## Current Experiments

- [EXP-0001: CodeGraph](EXP-0001-CodeGraph.md)
- [EXP-0002: Headroom](EXP-0002-Headroom.md)
