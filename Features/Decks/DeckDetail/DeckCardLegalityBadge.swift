import SwiftUI
import PokeTrainerLabDesignSystem

struct DeckCardLegalityBadge: View {
    @Environment(\.appTheme) private var appTheme
    let isIllegal: Bool
    let rotationRisk: Bool

    var body: some View {
        if isIllegal {
            Text(L10n.Decks.Detail.illegal)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(PTLColors.overlayText)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(appTheme.palette.danger)
                .clipShape(Capsule())
        } else if rotationRisk {
            Label(L10n.Decks.Competition.rotationRisk, systemImage: "clock.badge.exclamationmark")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(appTheme.palette.warning)
                .accessibilityLabel(L10n.Decks.Competition.rotationExplanation)
                .accessibilityIdentifier("deck.rotationRisk")
                .help(L10n.Decks.Competition.rotationExplanation)
        }
    }
}
