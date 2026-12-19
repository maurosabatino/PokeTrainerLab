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
3. Run `tools/verify-l10n.sh` and follow the TCG glossary/register in
   `Docs/architecture/localization-glossary.md` (`%lld` for integers,
   never bare `%d`).

```swift
// Features/Foo/L10n+Foo.swift
extension L10n {
    enum Foo {
        static let title = String(localized: "foo.title")
    }
}
```

## Colors

Use only `PTLColors` semantic tokens or the active theme palette
(`@Environment(\.appTheme)` → `appTheme.palette.*`). Never hardcode RGB
values or use `.black`/`.white` directly — they break dark mode.
Raw values live only in `DesignSystem/Tokens/PTLColors.swift`.

"Studio pulito" (approved 2026-12-15): cold clean neutrals, indigo accent,
mint for OK states, soft round shapes (card radius 24-28, grid cards
16-20, capsules, floating tab bar radius ~32 / margin 16), soft cold
shadows instead of hard borders, SF Rounded titles/numbers + SF Pro body
via `PTLTypography` (Dynamic Type styles only). Themes are modes with
identical structure: Studio = clean default (`#F4F6F9` bg, white surface,
`#E9EDF3` muted, `#17233B`/`#5B6B82` text, `#4C6FBF` accent, `#DCE6F7`
accentSoft, `#1E7A5A` success on `#C9F0DC` mint), Album = softer
collection variation (cold neutrals, never cream/peach), Arena = high
contrast. Text pairs meet WCAG AA in light/dark (`PTLDesignTokenTests`);
use `accentText`/`successText` for small text on soft fills, base
`accent`/`success` for fills and icons. State is never color alone:
badges/chips always carry text or an icon, targets are >= 44 pt.

| Token | Use |
|---|---|
| `palette.accent` / `PTLColors.accent` | Primary interactive fill |
| `palette.accentText` / `palette.accentSoft` | Accent text on soft fill / soft fill |
| `palette.textPrimary` / `PTLColors.primaryText` | Main body text |
| `palette.textSecondary` / `PTLColors.secondaryText` | Secondary / captions |
| `palette.background` / `PTLColors.appBackground` | Full-screen background |
| `palette.surface` / `PTLColors.cardBackground` | Card/list cell backgrounds |
| `palette.surfaceMuted` | Secondary surfaces, inactive chips |
| `palette.successText` / `palette.successSoft` | Positive state text / fill |
| `palette.warning` / `palette.warningSoft` | Warning text / fill |
| `palette.danger` / `palette.dangerSoft` | Error text / fill |

## Images

Always use `CachedAsyncImage` from `DesignSystem/`. Never use `AsyncImage` — it bypasses the disk cache and will re-download on every render.

```swift
// Correct
CachedAsyncImage(url: card.images.front) { phase in ... }

// Forbidden
AsyncImage(url: card.images.front)
```

## Native components and Liquid Glass

Prefer native SwiftUI components that support Liquid Glass
(`NavigationStack`, `TabView`, `.toolbar`/`ToolbarItem`, `List`, `Form`,
`.searchable`, sheets, menus) over custom chrome. Never stack a custom
bar over a native navigation or tab bar. Every screen uses an inline
navigation title. Main tabs show at most search + profile avatar +
overflow (`AppOverflowMenu`), each a separate `ToolbarItem` in
`.topBarTrailing` split by `ToolbarSpacer(.fixed)` so Liquid Glass
renders separate buttons instead of one grouped pill; never
`ToolbarItemGroup` or an `HStack` inside a toolbar item, and no custom
background/frame/badge on toolbar icons. Layout, sort, scan and import
live inside the overflow menu (`PTLLayoutPicker` for layout), per
Apple HIG. Floating overlays use `ptlGlassSurface()` and
`ptlProminentButtonStyle()` (DesignSystem): Liquid Glass on iOS 26+,
Latest-iOS-only personal app: deployment target tracks the newest iOS
(currently 27.0, SDK 27.3); no availability fallbacks. Content cards keep Studio pulito surfaces.
