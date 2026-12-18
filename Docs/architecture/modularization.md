# Modularization: current graph, boundaries, phased plan

Goal (Mauro, 2026-12-17): the app should be as lean to develop as
possible, modularized as much as sensible — incrementally and safely,
because this environment has no Swift toolchain and a big-bang target
split cannot be compile-verified here.

## Current graph (audited 2026-12-17)

```text
PokeTrainerLabDomain (SPM, Foundation only)
        ^                    ^
        |                    |
PokeTrainerLabData (SPM)     |        Shared (app + widget sources)
(GRDB, CloudKit)             |        Widget (extension target)
        ^                    |
        |                    |
App (composition root) -> Features/* + DesignSystem + Data/ + Domain/
                          (single app target, internal access)
```

- Domain: pure, ~125 files, no dependencies. Healthy.
- Data: GRDB/CloudKit/network behind Domain protocols. Healthy.
- App target monolith: `App/`, `Features/` (12 feature folders,
  Decks alone ~5.4k lines), `DesignSystem/`, app-only `Data/` and
  `Domain/` leftovers compile as one module with internal access.
  Cross-feature references are free today, which is exactly what makes
  extraction a compile-risky, access-control-heavy change.
- Widget: separate extension target sharing `Shared/` sources.
  App Intents + Live Activity (this round) reuse that boundary:
  `Shared/PendingAppAction.swift`,
  `Shared/TournamentLiveActivityAttributes.swift`.

## Boundaries enforced now

`tools/check-module-boundaries.sh` (manual, not CI — CI is declined)
fails when:

- `Features/` or `DesignSystem/` import `PokeTrainerLabData`;
- `DesignSystem/` imports feature/app code (one known exception:
  `PreviewSupport/TestPreviewFactory.swift` imports Domain for previews);
- `PokeTrainerLabDomain` imports anything beyond Foundation/os;
- `Shared/` imports anything beyond Foundation/ActivityKit.

Run it before closing a slice, alongside `make lint` on the Mac.

## Done in this round (foundations, statically verifiable)

1. `SettingsDependencies`: Settings no longer knows
   `AppDependencyContainer`; the composition root builds a typed
   dependency struct of Domain protocols. This is the pattern every
   future feature-module extraction needs.
2. Explicit framework dependencies in `project.yml` (AppIntents,
   ActivityKit on app + widget) instead of implicit linking.
3. New code placed on existing boundaries: global search logic in
   Domain, pending-action/live-activity types in `Shared/`, intents in
   `App/` (composition-root layer), guide/health UI as feature slices.

## Phased extraction plan (each phase compile-verified on Mac first)

1. **DesignSystem SPM package — DONE 2026-12-18 (PR #14, to compile-verify).**
   `PokeTrainerLabDesignSystem/` local package, SwiftUI/UIKit/Foundation
   only, tokens/components public, token tests moved into the package.
   Decouplings: `AppTheme.description` (L10n) is now an app extension,
   `TestPreviewFactory` moved to `App/PreviewSupport/`, and
   `CachedAsyncImage` depends on the `PTLImageLoading` protocol injected
   via environment (app `ImageDiskCache` conforms). Old `DesignSystem/`
   files cannot be deleted through the GitHub connector: they are out of
   every target/lint path and must be removed with one `git rm -r
   DesignSystem` on the Mac before merge.
2. **Shared SPM package.** `Shared/` becomes a package used by app,
   widget and intents; removes source-sharing duplication.
3. **Feature packages, leaf-first:** Onboarding, Pokedex, Calendar,
   CardScanner (small, few inbound references), then Search, Home,
   Tournaments, Collection, Settings, Decks last (largest, most
   cross-references: CardDetail, competition, shopping). Each feature
   gets a `*Dependencies` struct like Settings and depends on Domain +
   DesignSystem only; navigation destinations are injected by App as
   typed route values, not by importing sibling features.
4. **App-only Data/Domain leftovers** fold into Data package or Domain
   protocols (OfflineDownloadManager needs a Domain protocol first —
   it is the last App-type coupling inside Settings).

## How to add a feature (convention)

1. Domain first: model + repository protocol + use case + tests.
2. Data implementation behind the protocol, with a mock/fake for tests.
3. Feature folder: ViewModel (`@Observable @MainActor`), View,
   `L10n+Feature.swift` (6 languages), preview, ViewModel test.
4. Typed `FeatureDependencies` struct; App composition root builds it.
   No `AppDependencyContainer` references inside `Features/`.
5. No closure-parameterized logic: typed input structs/protocols.
6. Run boundary script + lint + tests on Mac; update file-map.

## What remains monolith, honestly

Features + app Data/Domain still compile as one target; DesignSystem is a package.
Extracting them without a compiler here would trade a known-working
structure for hundreds of unverifiable access-control edits; the phases
above are ordered so each step is small, reversible and verifiable on
Mauro's Mac before the next begins.
