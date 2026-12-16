import Foundation
import SwiftUI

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
        VStack(alignment: .leading, spacing: PTLSpacing.lg) {
            Spacer()
            Image(systemName: "square.stack.3d.up")
                .font(.system(size: 44))
                .foregroundStyle(theme.palette.accent)
            VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                Text(L10n.Onboarding.title)
                    .font(.largeTitle.weight(.bold))
                Text(L10n.Onboarding.subtitle)
                    .font(.body)
                    .foregroundStyle(PTLColors.secondaryText)
            }
            VStack(spacing: PTLSpacing.sm) {
                Button {
                    onAction(.importDeck)
                } label: {
                    Label(L10n.Onboarding.importDeck, systemImage: "square.and.arrow.down")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("onboarding.importDeck")
                Button {
                    onAction(.openCollection)
                } label: {
                    Label(L10n.Onboarding.openCollection, systemImage: "rectangle.stack")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                Button(L10n.Onboarding.explore) {
                    onAction(.explore)
                }
                .buttonStyle(.plain)
                .foregroundStyle(PTLColors.secondaryText)
            }
            Spacer()
        }
        .padding(PTLSpacing.lg)
        .background(theme.palette.background)
        .interactiveDismissDisabled()
    }
}

#Preview {
    OnboardingView { _ in }
}
