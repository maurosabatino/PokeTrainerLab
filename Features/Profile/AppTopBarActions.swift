import SwiftUI

/// Actions for the always-reachable top bar: global search and profile.
/// Injected by `RootView` through the environment so every main screen
/// shows the same search + avatar pair without owning the sheets.
struct AppTopBarActions {
    var openSearch: () -> Void
    var openProfile: () -> Void
    /// Initial shown in the avatar circle; empty shows a person symbol.
    var avatarInitial: String

    static let inactive = AppTopBarActions(
        openSearch: {}, openProfile: {}, avatarInitial: ""
    )
}

private struct AppTopBarActionsKey: EnvironmentKey {
    static let defaultValue = AppTopBarActions.inactive
}

extension EnvironmentValues {
    var appTopBarActions: AppTopBarActions {
        get { self[AppTopBarActionsKey.self] }
        set { self[AppTopBarActionsKey.self] = newValue }
    }
}

/// Search + profile avatar toolbar items, shared by the four main tabs.
///
/// Native Liquid Glass toolbar, per Apple HIG: each action is its own
/// `ToolbarItem` and a fixed `ToolbarSpacer` breaks the system grouping,
/// so search and avatar render as separate glass buttons instead of one
/// shared pill. No custom background, frame or capsule on the icons: the
/// system provides sizing, spacing and glass. The bottom tab bar keeps
/// only destinations: Home, Decks, Collection, Pokédex. Settings lives
/// inside Profile behind a prominent CTA.
///
/// Screens add at most one more trailing item after this pair — the
/// overflow menu (`AppOverflowMenu`), preceded by its own fixed spacer —
/// so a main tab never shows more than search + avatar + overflow.
struct AppTopBarToolbarContent: ToolbarContent {
    @Environment(\.appTopBarActions) private var actions

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button(action: actions.openSearch) {
                Image(systemName: "magnifyingglass")
            }
            .accessibilityLabel(L10n.Common.Tab.search)
            .accessibilityIdentifier("topbar.search")
        }

        ToolbarSpacer(.fixed, placement: .topBarTrailing)

        ToolbarItem(placement: .topBarTrailing) {
            Button(action: actions.openProfile) {
                avatar
            }
            .accessibilityLabel(L10n.Profile.openProfile)
            .accessibilityIdentifier("topbar.profile")
        }
    }

    /// Initial (or person symbol) with no custom circle behind it: the
    /// system glass button is the avatar's circle, same size and shape
    /// as the neighbouring search button.
    @ViewBuilder
    private var avatar: some View {
        if actions.avatarInitial.isEmpty {
            Image(systemName: "person.fill")
        } else {
            Text(verbatim: actions.avatarInitial)
                .font(.body.weight(.semibold))
        }
    }
}

/// Overflow menu for a screen's secondary toolbar actions (layout,
/// sort, scan, import, share, …), per Apple HIG: one `ellipsis` item —
/// plain symbol, the glass button supplies the circle — instead of a
/// row of competing icons. Place it in its own `ToolbarItem`, after a
/// fixed `ToolbarSpacer`, so it stays a separate glass button.
struct AppOverflowMenu<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        Menu {
            content()
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel(L10n.Common.moreActions)
        .accessibilityIdentifier("toolbar.overflow")
    }
}
