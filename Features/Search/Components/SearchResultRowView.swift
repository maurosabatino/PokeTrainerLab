import SwiftUI
import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem

struct SearchResultRowView: View {
    @Environment(\.appTheme) private var appTheme
    let card: PokemonCard

    var body: some View {
        HStack(spacing: PTLSpacing.md) {
            typeIndicator

            VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                Text(card.name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(appTheme.palette.textPrimary)
                    .lineLimit(1)

                HStack(spacing: PTLSpacing.xs) {
                    PTLBadge(card.setAbbreviation)

                    Text(card.collectorNumber.full)
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)

                    if let rarity = card.rarity?.designation {
                        Text(verbatim: "· \(rarity)")
                            .font(.caption)
                            .foregroundStyle(appTheme.palette.textSecondary)
                            .lineLimit(1)
                    }
                }
            }

            Spacer()
        }
        .padding(.vertical, PTLSpacing.xxs)
    }

    private var typeIndicator: some View {
        ZStack {
            RoundedRectangle(cornerRadius: PTLCornerRadius.md)
                .fill(card.cardType.indicatorBackground(theme: appTheme))
                .frame(width: 40, height: 40)

            Image(systemName: card.cardType.systemImage)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(card.cardType.indicatorForeground(theme: appTheme))
        }
    }
}

private extension CardType {
    var systemImage: String {
        switch self {
        case .pokemon: "pawprint.fill"
        case .trainer: "person.fill"
        case .energy: "bolt.fill"
        case .unknown: "questionmark"
        }
    }

    func indicatorBackground(theme: AppTheme) -> Color {
        switch self {
        case .pokemon: theme.palette.accent.opacity(0.15)
        case .trainer: theme.palette.successSoft
        case .energy: PTLColors.amber.opacity(0.20)
        case .unknown: theme.palette.surfaceMuted
        }
    }

    func indicatorForeground(theme: AppTheme) -> Color {
        switch self {
        case .pokemon: theme.palette.accent
        case .trainer: theme.palette.successText
        case .energy: PTLColors.amber
        case .unknown: theme.palette.textSecondary
        }
    }
}
