# Poké TrainerLab — Documentation

This vault is organized into six sections. Use the links below as entry points.

---

## Sections

### 01 Product
The single source of truth for product vision, persona, principles, and roadmap.

- [[Product Operating Model]] — vision, persona, principles, scope, roadmap v0.1–v0.8

### 02 UX
User research, flows, wireframes, and UX decisions.

*(In progress)*

### 03 Architecture
Technical architecture, data flows, and domain model documentation.

- [[Overview]] — layers, dependency flow, all modules and their responsibilities
- [[DataFlow]] — startup sequence, loading strategy, caching, threading model
- [[CardIdentity]] — the three identity levels (variantID, functionalCardID, deckLimitID) and their correct usage
- [[DesignSystem]] — design tokens (PTLSpacing, PTLColors, PTLCornerRadius), component library, conventions

### 04 Features
Per-feature specifications: purpose, flows, components, data dependencies, known gaps.

- [[Collection]] — set list → expansion → card detail, ownership tracking
- [[Decks]] — import, validation, gap analysis, export
- [[Search]] — cross-expansion search with competitive-tag filtering

### 05 Decisions
Architecture Decision Records (ADRs) — key technical decisions and their rationale.

- [[ADR-001-CleanArchitecture]] — why Clean Architecture with constructor injection
- [[ADR-002-MalieDataSource]] — why Malie as primary card data source
- [[ADR-003-BackgroundFirstLoading]] — why background-first progressive loading

### 06 Retrospectives
Sprint and milestone retrospectives.

*(In progress)*

---

## Quick reference

| I want to… | Go to |
|---|---|
| Understand the product vision | [[Product Operating Model]] |
| See what's next on the roadmap | [[Product Operating Model#Roadmap]] |
| Understand how a feature works end-to-end | [[04 Features/…]] |
| Understand data loading and caching | [[DataFlow]] |
| Know which card ID to use for what | [[CardIdentity]] |
| Add a new design system component | [[DesignSystem#Conventions]] |
| Understand a key technical decision | [[05 Decisions/…]] |
