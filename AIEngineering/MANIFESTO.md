# AI Engineering Manifesto

## 1. Documentation As Cache

Documentation is not the product. It is a cache of decisions, maps, and workflows that saves future reads.

If a document does not answer a concrete question, it should not exist.

## 2. Context On Demand

Agents should request context progressively. Start with the smallest artifact that can answer the question.

Do not read broad source trees when a repo map, CodeGraph query, or focused `rg` search is enough.

## 3. Progressive Context Disclosure

Every layer of context should unlock the next layer:

- repository entry point
- file map or semantic query
- focused source files
- tests and fixtures
- implementation details

Skip layers only when the task clearly requires exact code immediately.

## 4. Prefer Semantic Navigation Over Brute-Force Reading

Use semantic tools for symbols, call paths, dependencies, and blast radius.

Use direct file reads for exact edits, tests, and final verification.

## 5. Token Cost Is An Architectural Concern

Tokens are not just a billing detail. Large context changes behavior, increases latency, hides signal, and makes agents less reliable.

Good repository architecture includes good context architecture.

## 6. Experiments Over Hype

Tools must prove value on real tasks in this repo.

Claims are not enough. The lab records problem, hypothesis, setup, observations, decision, and follow-up benchmark ideas.

## 7. Tools Are Optional Until Proven

No tool becomes mandatory because it is interesting.

Optional tools must fail clearly when absent and must not break build, test, lint, or normal development.

## 8. Source Code Remains Source Of Truth

Documentation can guide. Code decides.

Before modifying behavior, agents must inspect the exact source and relevant tests.

## 9. ADR Only For Expensive Decisions

Write an ADR when a decision is costly to reverse, likely to be rediscovered, or affects multiple future tasks.

Do not create ADRs for small tactical choices.

## 10. Small, Verifiable Changes

Prefer narrow patches with targeted verification.

Do not bundle methodology, tooling, product behavior, and cleanup in the same change.

## 11. Preserve Human Control

Agent workflows should make work easier to inspect, not harder.

Generated state, caches, proxies, and MCP config must stay opt-in unless explicitly adopted.

## 12. Measure Before Standardizing

A stable workflow should have evidence:

- faster orientation
- fewer irrelevant reads
- clearer outputs
- lower token usage
- no loss of correctness
