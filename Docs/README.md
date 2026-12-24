# Poké TrainerLab Documentation

`Docs/` is the canonical documentation root for this repository. This vault is organized into product, architecture, feature, decision, and agent-ready references. Use this page as the main index.

## Agent-Ready Entry Points

- [Atlante delle schermate](SCREEN_ATLAS.md) — navigazione, funzioni e catture reali; include stati non fotografati.

- [Product Vision](product/vision.md) - what Poké TrainerLab is, who it serves, and what it optimizes for.
- [Audit integrato catalogo (24 dicembre 2026)](architecture/catalog-audit-2026-12-24.md) — esiti, lacune e backlog riproducibile.
- [Architecture Overview](architecture/overview.md) - SwiftUI, MVVM, dependency container, repositories, persistence, dataset, and sync direction.
- [Manuale di performance](architecture/performance.md) - concorrenza, cataloghi grandi, audit dei flussi e verifica con Instruments.
- [Feature Slice](architecture/feature-slice.md) - required implementation pattern for each feature.
- [Headroom Spike](architecture/headroom-spike.md) - optional evaluation of context compression for long agent tool output.
- [Frontend Roadmap](tasks/frontend-roadmap.md) - milestone-level roadmap for the app UI and local data path.
- [ADR-0001: Agent-Ready Repository](decisions/ADR-0001-agent-ready-repository.md) - why this repository is structured for AI-assisted work.
- [Release Readiness](release/testflight-checklist.md) - TestFlight/App Store checklist; alongside it the [privacy policy](release/privacy-policy.md), [App Store metadata draft](release/app-store-metadata.md) and [screenshot plan](release/screenshot-plan.md) (all pending Mac/device verification and a public privacy URL).
- [Assessment Checklist](assessment-checklist.md) - living status of the 2026-12-15 technical/UX assessment fixes (P0/P1/P2 gates).
- [AI Engineering Lab](../AIEngineering/README.md) - token-efficiency experiments, maturity model, and agent workflow playbooks.
- [Agent Repo Map](agents/repo-map.md) - minimal token-efficient map for locating code.
- ASEF CLI: `../Tools/ASEF` - local agentic/token-efficiency repository report.
- `../AGENTS.md` - full operating rules for agents.
- `../CLAUDE.md` - short command-focused guide.

## Sections

### 01 Product

The single source of truth for product vision, persona, principles, and roadmap.

- [[Product Operating Model]] - vision, persona, principles, scope, roadmap v0.1-v0.8 plus vNext (immediate official decklist PDF, v1.1 deep collection, v1.2 testing lab, v1.3 league day)

### 02 UX

User research, flows, wireframes, and UX decisions.

- [Atlante delle schermate](SCREEN_ATLAS.md) — mappa della UI navigabile e copertura delle catture.

### 03 Architecture

Technical architecture, data flows, and domain model documentation.

- [[Overview]] - layers, dependency flow, all modules and their responsibilities
- [[DataFlow]] - startup sequence, loading strategy, caching, threading model
- [[CardIdentity]] - the three identity levels and their correct usage
- [[DesignSystem]] - design tokens, component library, conventions

### 04 Features

Per-feature specifications: purpose, flows, components, data dependencies, known gaps.

- [[Collection]] - set list to expansion to card detail, ownership tracking
- [[Decks]] - import, validation, gap analysis, export
- [[Search]] - cross-expansion search with competitive-tag filtering

### 05 Decisions

Architecture Decision Records (ADRs): key technical decisions and their rationale.

- [[ADR-001-CleanArchitecture]] - why Clean Architecture with constructor injection
- [[ADR-002-MalieDataSource]] - why Malie as primary card data source
- [[ADR-003-BackgroundFirstLoading]] - why background-first progressive loading
- [[ADR-004-FeaturesDataBoundary]] - Features depend on Domain protocols, concretes only in App (Proposed until residuals are filled in)
- [ADR-0001: Agent-Ready Repository](decisions/ADR-0001-agent-ready-repository.md)

### 06 Retrospectives

Sprint and milestone retrospectives.

In progress.

## Quick Reference

| I want to... | Go to |
|---|---|
| Understand the product vision | [[Product Operating Model]] and [Product Vision](product/vision.md) |
| Look up a screen or its screenshot | [Atlante delle schermate](SCREEN_ATLAS.md) |
| See what's next on the roadmap | [[Product Operating Model#Roadmap]] and [Frontend Roadmap](tasks/frontend-roadmap.md) |
| Understand the app architecture | [[Overview]] and [Architecture Overview](architecture/overview.md) |
| Add a new feature slice | [Feature Slice](architecture/feature-slice.md) |
| Understand data loading and caching | [[DataFlow]] |
| Know which card ID to use for what | [[CardIdentity]] |
| Add a new design system component | [[DesignSystem#Conventions]] |
| Understand a key technical decision | [[05 Decisions/...]] |
| Find implementation guidance for agents | `agents/` and `../AGENTS.md` |
