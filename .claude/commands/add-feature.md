---
name: add-feature
description: Scaffold a new SwiftUI feature under Features/<Name>/ (View + ViewModel + L10n file + xcstrings entry). Use when the user asks for "aggiungi feature X", "scaffold feature X", "nuova schermata X", or similar. Inputs: PascalCase feature name (e.g. "Stats", "MatchTracker").
---

# add-feature

Scaffold a new SwiftUI feature folder matching the codebase conventions defined in `Docs/agents/swiftui-patterns.md`.

## Inputs

Parse from the user's prompt:

- **`<Name>`** — required. PascalCase feature name (e.g. `Stats`, `MatchTracker`). If absent or ambiguous, ASK the user before doing anything.
- **wire-tab?** — optional. Did the user ask for it to appear in the tab bar? If yes, add the wiring instructions at the end (see Step 7). If unclear, ask.

## Validation (before writing anything)

1. `<Name>` matches `^[A-Z][A-Za-z0-9]+$`. Otherwise, refuse and ask.
2. `Features/<Name>/` does NOT already exist. If it does, STOP and tell the user — never overwrite.
3. The xcstrings key `<name_snake>.title` (derived in Step 4) is not already present in `Resources/Localizable.xcstrings`. If it is, ask before proceeding.

## Steps

### 1. Create the folder

```bash
mkdir -p Features/<Name>
```

### 2. Write `Features/<Name>/<Name>View.swift`

Minimal SwiftUI shell. Inject only what the VM actually needs — for the scaffold, leave it dependency-free:

```swift
import SwiftUI
import PokeTrainerLabDomain

struct <Name>View: View {
    @State private var viewModel: <Name>ViewModel

    init(viewModel: <Name>ViewModel = <Name>ViewModel()) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(L10n.<Name>.title)
                .task { await viewModel.load() }
        }
    }

    @ViewBuilder private var content: some View {
        if viewModel.isLoading {
            ProgressView()
        } else if let message = viewModel.errorMessage {
            ContentUnavailableView(L10n.Common.Error.title, systemImage: "exclamationmark.triangle", description: Text(message))
        } else {
            // TODO: real content
            Text(verbatim: "TODO")
        }
    }
}
```

### 3. Write `Features/<Name>/<Name>ViewModel.swift`

Copy `Docs/agents/templates/Feature-ViewModel.swift.txt`, replace `Foo` with `<Name>`, and **remove** the `cardRepository` dependency from the scaffold version (the user adds the real deps later). Result:

```swift
import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class <Name>ViewModel {
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    private let logger: AppLogger?

    init(logger: AppLogger? = nil) {
        self.logger = logger
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        // TODO: load real data
        errorMessage = nil
    }
}
```

### 4. Write `Features/<Name>/L10n+<Name>.swift`

Derive `<name_snake>` from `<Name>` (insert `_` before each uppercase letter except the first, then lowercase — e.g. `MatchTracker` → `match_tracker`).

```swift
extension L10n {
    enum <Name> {
        static let title = String(localized: "<name_snake>.title")
    }
}
```

### 5. Add the L10n key to `Resources/Localizable.xcstrings`

Use `jq` to insert one entry under `.strings["<name_snake>.title"]`. Italian is the source language (sourceLanguage = "it"). Mark the other 5 languages as `state: "new"` so Xcode flags them for translation. Use `<Name>` as the placeholder Italian text — the user is expected to edit it.

```bash
# replace <name_snake> and <Name> first
jq '.strings["<name_snake>.title"] = {
  "localizations": {
    "it": { "stringUnit": { "state": "translated", "value": "<Name>" } },
    "en": { "stringUnit": { "state": "new",        "value": "<Name>" } },
    "de": { "stringUnit": { "state": "new",        "value": "<Name>" } },
    "es": { "stringUnit": { "state": "new",        "value": "<Name>" } },
    "fr": { "stringUnit": { "state": "new",        "value": "<Name>" } },
    "pt": { "stringUnit": { "state": "new",        "value": "<Name>" } }
  }
}' Resources/Localizable.xcstrings > Resources/Localizable.xcstrings.tmp \
  && mv Resources/Localizable.xcstrings.tmp Resources/Localizable.xcstrings
```

### 6. project.yml check

Read `project.yml` and confirm `Features/` is included via a glob (the common case in this repo). If it isn't, tell the user to run `make generate` after editing `project.yml`. Do not modify `project.yml` yourself unless explicitly asked.

### 7. Wiring (only if user asked for a tab)

Tell the user — do NOT auto-modify `App/RootView.swift`, the dep wiring is feature-specific. Output:

> To add `<Name>View` to the tab bar, paste this inside `App/RootView.swift`'s `TabView`:
>
> ```swift
> <Name>View()
>     .tabItem {
>         Label(L10n.Common.Tab.<nameCamel>, systemImage: "<sfsymbol>")
>     }
> ```
>
> Then add `static let <nameCamel> = String(localized: "common.tab.<name_snake>")` to `App/L10n+Common.swift`, and add the matching `common.tab.<name_snake>` entry to `Resources/Localizable.xcstrings` (use `/add-l10n-key Common <nameCamel> "<italian>"`).

### 8. Summary to user

End with a 3-line recap:

```
Scaffolded Features/<Name>/ (View, ViewModel, L10n+<Name>.swift).
Added "<name_snake>.title" to Localizable.xcstrings (5 langs marked "new" — translate before merging).
[If tab wiring requested] Paste the snippet above into RootView.
```

## Conventions to enforce

- ViewModel: `@Observable @MainActor final class`, plain `private let` for deps (NO `@ObservationIgnored` on `let`), `private(set) var isLoading`/`errorMessage`. See `Docs/agents/swiftui-patterns.md`.
- L10n key naming: dot-separated snake_case (e.g. `match_tracker.title`), camelCase in Swift identifier (e.g. `static let title`). Italian is the source language.
- Never use `print()`, `fatalError`, `AsyncImage`, hardcoded `Text("...")` (3+ chars) — see CLAUDE.md hard rules.
- Run `make lint` after scaffolding to confirm the new files pass SwiftLint.
- **Heads-up on xcstrings diff:** the `jq` edit in Step 5 will rewrite `Localizable.xcstrings` with `"key":` (no space before colon) and inline empty `{}` objects, whereas Xcode uses `"key" :` and multi-line empty objects. Git will show every line changed even though only one key was added. Either open the file in Xcode once afterwards to normalise, or commit the noisy diff. Tell the user which.
