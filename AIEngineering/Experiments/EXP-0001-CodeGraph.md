# EXP-0001: CodeGraph

## Problem

Agents waste tokens when they discover code structure by reading broad file trees or opening many files before knowing which symbols matter.

PokeTrainerLab has multiple layers: SwiftUI features, domain use cases, repository protocols, GRDB persistence, sync, and tests. A single behavior can cross several modules.

## Hypothesis

CodeGraph can reduce orientation cost by answering symbol, caller, callee, and dependency questions before exact source reads.

## Setup

CodeGraph was evaluated as an optional local tool only. The repo added a non-invasive spike document and an optional `make agent-index` wrapper in earlier work. Generated `.codegraph/` state is ignored and not committed.

No MCP setup is required. Normal development must still work without CodeGraph.

## Observations

CodeGraph found:

- `UpdateCardOwnershipUseCase`
- `CardOwnershipRepository`
- `GRDBCardOwnershipRepository`
- `RecordMappers`
- `CardOwnershipRecord`
- `AppDatabase` wiring
- callers from `CardDetailViewModel`

It gave a quick path from domain use case to persistence without reading the whole repo.

## Real Case: UpdateCardOwnershipUseCase To Persistence

The analyzed flow was:

```text
CardDetailViewModel
  -> UpdateCardOwnershipUseCase.increment/decrement
  -> CardOwnershipRepository
  -> GRDBCardOwnershipRepository
  -> RecordMappers
  -> CardOwnershipRecord
  -> card_ownership table
```

After CodeGraph identified the path, exact source files were read before changing code.

## Insight Found

The analysis exposed a domain mismatch:

- UI removed ownership from `ownershipsByVariantID` when copies reached zero.
- `UpdateCardOwnershipUseCase.decrement` still saved a `card_ownership` row with `copies_count = 0`.
- The chosen domain rule is now: absence of row means not owned; presence of row means owned.

That led to a small use-case patch: decrement to zero calls `deleteOwnership(for:)` instead of saving zero.

## Decision

CodeGraph remains optional but useful.

It is appropriate for:

- symbol lookup
- call paths
- dependency paths
- blast-radius discovery
- deciding which files to read next

It is not a replacement for exact source reads before code edits.

## Next Benchmarks

- Compare CodeGraph vs `rg` for finding a ViewModel-to-persistence path.
- Measure number of files read before first correct hypothesis.
- Test stale-index behavior after edits.
- Evaluate whether CodeGraph helps with sync and image-cache flows.
- Record cases where CodeGraph misses Swift symbols or produces ambiguous results.
