import SwiftUI
import PokeTrainerLabDesignSystem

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
/// The bottom tab bar keeps only destinations: Home, Decks, Collection,
/// Pokédex. Settings lives inside Profile behind a prominent CTA.
struct AppTopBarToolbarContent: ToolbarContent {
    @Environment(\.appTopBarActions) private var actions
    @Environment(\.appTheme) private var appTheme

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button(action: actions.openSearch) {
                Image(systemName: "magnifyingglass")
                    .frame(minWidth: 36, minHeight: 36)
                    .background(appTheme.palette.surface, in: Circle())
            }
            .accessibilityLabel(L10n.Common.Tab.search)
            .accessibilityIdentifier("topbar.search")

            Button(action: actions.openProfile) {
                avatar
            }
            .accessibilityLabel(L10n.Profile.openProfile)
            .accessibilityIdentifier("topbar.profile")
        }
    }

    private var avatar: some View {
        ZStack {
            Circle()
                .fill(appTheme.palette.accent)
                .frame(width: 36, height: 36)
            if actions.avatarInitial.isEmpty {
                Image(systemName: "person.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(appTheme.palette.onAccent)
            } else {
                Text(verbatim: actions.avatarInitial)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(appTheme.palette.onAccent)
            }
        }
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(Circle())
    }
}
