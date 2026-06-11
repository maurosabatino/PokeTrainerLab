# Task 1 Exit Criteria

Task 1 covers the data/domain foundation for Poké TrainerLab.

It can be considered complete when the following conditions are met:

- Project builds successfully.
- Unit tests pass.
- Code coverage is enabled on the main scheme.
- Critical Domain/Data paths have meaningful coverage.
- Malie mapping critical fields are covered.
- Card identity levels are documented and tested.
- Collection slot grouping is documented and tested.
- Deck import parsing/resolution is tested.
- Deck validation foundation is tested.

## Coverage focus

Task 1 does not require high global UI coverage.

The coverage target applies primarily to:

- `Domain/Models`
- `Domain/UseCases`
- `Data/Mappers`
- critical `Data/Malie` decoding/loading paths

Target:

- Core Domain/Data: at least 80%
- Critical use cases: close to 100%
- SwiftUI presentation: not blocking for Task 1

## Background-first data loading

All massive loading operations must be background-first.

The UI must never wait for the full preload of remote datasets.

Rules:

- The Collection must be usable as soon as the set index is available.
- Expansion JSON files may be downloaded in background for the selected language.
- Derived expansion metadata must be calculated progressively.
- Remote data must pass through local cache.
- If preload fails, the app must continue working with cached, bundled, or partial data.
- Opening a specific expansion can trigger an on-demand load if the background preload has not completed yet.

