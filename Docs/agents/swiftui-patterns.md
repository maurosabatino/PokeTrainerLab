# SwiftUI Patterns

Read this when working on: ViewModels, async work in views, L10n strings, colors, images.

## ViewModel pattern

Real example: `Features/Home/HomeViewModel.swift`. Skeleton:

```swift
import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class FooViewModel {
    private(set) var items: [PokemonCard] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    private let cardRepository: CardRepository
    private let logger: AppLogger?

    init(cardRepository: CardRepository, logger: AppLogger? = nil) {
        self.cardRepository = cardRepository
        self.logger = logger
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            items = try await cardRepository.cards()
            errorMessage = nil
        } catch {
            logger?.error("FooViewModel.load failed: \(error)")
            errorMessage = String(describing: error)
        }
    }
}
```

- **Never use `ObservableObject` / `@Published`** — the codebase is fully on `@Observable` (iOS 17+).
- `private let` dependencies do **not** need `@ObservationIgnored`. `@Observable` only auto-tracks stored `var` properties.
- Do **not** add a `nonisolated(unsafe) var loadTask` field unless the VM genuinely needs to cancel work in `deinit`. The view's `.task { }` already cancels on disappear.
- Drop-in template: `Docs/agents/templates/Feature-ViewModel.swift.txt`.

## Concurrency rules

| Pattern | Use | Forbidden |
|---|---|---|
| `.task { await vm.load() }` | Preferred for view lifecycle async work | — |
| `Task { @MainActor in ... }` | Bridge from non-isolated callback to main actor | — |
| `[weak viewModel]` | In escaping closures that capture the VM | — |
| `Task.detached` | Only when explicitly needed to escape actor isolation | Never as a default |
| `nonisolated(unsafe)` | Only for properties accessed in `deinit` | Never for regular mutation |
| `@MainActor.assumeIsolated` | Never in deinit — `deinit` isolation is not guaranteed | — |

Do not use `.onAppear { Task { } }` — use `.task { }` instead (auto-cancelled on disappear).

## Strings: L10n pattern

The SwiftLint rule `no_hardcoded_strings` fires on `Text("literal with 3+ chars")`. Every user-facing string must go through `L10n`:

```swift
// Correct
Text(L10n.Common.Tab.collection)
Text(L10n.CardDetail.trainerDetailsTitle)

// Also acceptable — bypasses regex, for technical/composed strings
Text(verbatim: "\(card.setCode) · \(card.collectorNumber.full)")
Text(count, format: .number)          // for plain integers

// Triggers warning
Text("Dettagli Trainer")
Text("\(count) carte")
```

**Adding a new L10n key:**
1. Add a `static let` to the appropriate `L10n+Feature.swift` in the feature folder.
2. Add the key to `Resources/Localizable.xcstrings` with translations for all 6 languages.

```swift
// Features/Foo/L10n+Foo.swift
extension L10n {
    enum Foo {
        static let title = String(localized: "foo.title")
    }
}
```

## Colors

Use only `PTLColors` semantic tokens. Never hardcode RGB values or use `.black`/`.white` directly — they break dark mode.

| Token | Use |
|---|---|
| `PTLColors.accent` / `PTLColors.binderBlue` | Primary interactive color |
| `PTLColors.primaryText` | Main body text (`Color.primary`) |
| `PTLColors.secondaryText` | Secondary / captions (`Color.secondary`) |
| `PTLColors.appBackground` | Full-screen background |
| `PTLColors.cardBackground` | Card/list cell backgrounds |
| `PTLColors.variantBadgeBackground` / `variantBadgeText` | Foil variant badges |
| `PTLColors.success` | Positive state |
| `PTLColors.amber` / `PTLColors.warning` | Warning state |

## Images

Always use `CachedAsyncImage` from `DesignSystem/`. Never use `AsyncImage` — it bypasses the disk cache and will re-download on every render.

```swift
// Correct
CachedAsyncImage(url: card.images.front) { phase in ... }

// Forbidden
AsyncImage(url: card.images.front)
```
