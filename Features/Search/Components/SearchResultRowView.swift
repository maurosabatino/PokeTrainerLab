import SwiftUI
import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem

struct SearchResultRowView: View {
    let card: PokemonCard

    var body: some View {
        HStack(spacing: PTLSpacing.md) {
            typeIndicator

            VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                Text(card.name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(PTLColors.primaryText)
                    .lineLimit(1)

                HStack(spacing: PTLSpacing.xs) {
                    PTLBadge(card.setAbbreviation)

                    Text(card.collectorNumber.full)
                        .font(.caption)
                        .foregroundStyle(PTLColors.secondaryText)

                    if let rarity = card.rarity?.designation {
                        Text(verbatim: "· \(rarity)")
                            .font(.caption)
                            .foregroundStyle(PTLColors.secondaryText)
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
                .fill(card.cardType.indicatorBackground)
                .frame(width: 40, height: 40)

            Image(systemName: card.cardType.systemImage)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(card.cardType.indicatorForeground)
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

    var indicatorBackground: Color {
        switch self {
        case .pokemon: PTLColors.binderBlue.opacity(0.15)
        case .trainer: PTLColors.successSoft
        case .energy: PTLColors.amber.opacity(0.20)
        case .unknown: PTLColors.surfaceMuted
        }
    }

    var indicatorForeground: Color {
        switch self {
        case .pokemon: PTLColors.binderBlue
        case .trainer: PTLColors.successText
        case .energy: PTLColors.amber
        case .unknown: Color.secondary
        }
    }
}
