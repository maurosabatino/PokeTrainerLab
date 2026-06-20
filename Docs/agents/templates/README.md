# Templates

Drop-in skeletons calibrated against the real codebase. They are `.txt` (not `.swift`) so SwiftLint and the Xcode build skip them.

| File | Where to copy it |
|---|---|
| `Feature-ViewModel.swift.txt` | `Features/<Feature>/<Foo>ViewModel.swift` |
| `Domain-UseCase.swift.txt` | `PokeTrainerLabDomain/Sources/PokeTrainerLabDomain/UseCases/<Group>/FooUseCase.swift` |
| `Domain-UseCase-Tests.swift.txt` | `PokeTrainerLabDomain/Tests/PokeTrainerLabDomainTests/<Group>/FooUseCaseTests.swift` |

Read the header comments in each template — they list the conventions the file already matches so you don't have to rediscover them.

When in doubt, also look at the corresponding real example:
- ViewModel → `Features/Home/HomeViewModel.swift`
- UseCase → `PokeTrainerLabDomain/Sources/PokeTrainerLabDomain/UseCases/Cards/FilterCardsUseCase.swift`
- UseCase test → `PokeTrainerLabDomain/Tests/PokeTrainerLabDomainTests/Cards/FilterCardsUseCaseTests.swift`
