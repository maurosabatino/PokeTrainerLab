import Foundation
import SwiftUI
import PokeTrainerLabDesignSystem

/// First-value onboarding gate. Existing users (a deck or owned cards
/// already present) never see it; completing or skipping persists so it
/// shows at most once.
enum OnboardingGate {
    struct Input: Sendable {
        let hasCompletedOnboarding: Bool
        let deckCount: Int
        let ownedCopiesCount: Int
    }

    static func shouldPresent(_ input: Input) -> Bool {
        !input.hasCompletedOnboarding && input.deckCount == 0 && input.ownedCopiesCount == 0
    }
}

struct OnboardingCompletionStore: Sendable {
    static let defaultsKey = "onboarding.completed.v1"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var hasCompleted: Bool {
        defaults.bool(forKey: Self.defaultsKey)
    }

    func markCompleted() {
        defaults.set(true, forKey: Self.defaultsKey)
    }
}

enum OnboardingAction: Sendable {
    case importDeck
    case openCollection
    case explore
}

/// One screen, one decision: get to the first useful thing (import a deck
/// and see what is missing, or start the collection) instead of a tour.
struct OnboardingView: View {
    @Environment(\.appTheme) private var theme
    let onAction: (OnboardingAction) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PTLSpacing.lg) {
                Image(systemName: "square.stack.3d.up")
                    .font(.title.weight(.semibold))
                    .foregroundStyle(theme.palette.accentText)
                    .frame(width: 64, height: 64)
                    .background(
                        theme.palette.accentSoft,
                        in: RoundedRectangle(cornerRadius: theme.cornerRadius)
                    )
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                    Text(L10n.Onboarding.title)
                        .font(PTLTypography.largeTitle)
                        .foregroundStyle(theme.palette.textPrimary)
                    Text(L10n.Onboarding.subtitle)
                        .font(PTLTypography.body)
                        .foregroundStyle(theme.palette.textSecondary)
                }
                VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                    featureRow(systemImage: "square.stack.3d.up", title: L10n.Onboarding.featureDecks)
                    featureRow(systemImage: "rectangle.stack", title: L10n.Onboarding.featureCollection)
                    featureRow(systemImage: "chart.bar", title: L10n.Onboarding.featureCompetition)
                }
                .padding(PTLSpacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    theme.palette.surface,
                    in: RoundedRectangle(cornerRadius: theme.cornerRadius)
                )
                VStack(spacing: PTLSpacing.sm) {
                    Button {
                        onAction(.importDeck)
                    } label: {
                        Label(L10n.Onboarding.importDeck, systemImage: "square.and.arrow.down")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(theme.palette.accent)
                    .accessibilityIdentifier("onboarding.importDeck")
                    Button {
                        onAction(.openCollection)
                    } label: {
                        Label(L10n.Onboarding.openCollection, systemImage: "rectangle.stack")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .tint(theme.palette.accent)
                    Button(L10n.Onboarding.explore) {
                        onAction(.explore)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(theme.palette.textSecondary)
                    .frame(minHeight: 44)
                }
            }
            .padding(PTLSpacing.lg)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .background(theme.palette.background)
        .interactiveDismissDisabled()
    }

    private func featureRow(systemImage: String, title: String) -> some View {
        HStack(spacing: PTLSpacing.sm) {
            Image(systemName: systemImage)
                .foregroundStyle(theme.palette.accentText)
                .frame(width: 32, height: 32)
                .background(theme.palette.accentSoft, in: Circle())
                .accessibilityHidden(true)
            Text(title)
                .font(PTLTypography.subheadlineSemibold)
                .foregroundStyle(theme.palette.textPrimary)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    OnboardingView { _ in }
}
