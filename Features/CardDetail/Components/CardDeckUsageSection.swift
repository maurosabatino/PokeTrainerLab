import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// Decks that play the card shown in Card Detail (exact printing or a playable
/// equivalent with the same `deckLimitID`). Tapping a row opens the deck.
struct CardDeckUsageSection<DeckDestination: View>: View {
    @Environment(\.appTheme) private var appTheme
    let usages: [CardDeckUsage]
    @ViewBuilder let deckDestination: (Deck) -> DeckDestination

    var body: some View {
        PTLCardContainer {
            if usages.isEmpty {
                Text(L10n.CardDetail.decksEmpty)
                    .font(.subheadline)
                    .foregroundStyle(appTheme.palette.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(usages.enumerated()), id: \.element.id) { index, usage in
                        if index > 0 {
                            Divider()
                        }
                        NavigationLink {
                            deckDestination(usage.deck)
                        } label: {
                            row(for: usage)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func row(for usage: CardDeckUsage) -> some View {
        HStack(spacing: PTLSpacing.md) {
            VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                Text(verbatim: usage.deck.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(appTheme.palette.textPrimary)
                HStack(spacing: PTLSpacing.sm) {
                    Text(L10n.CardDetail.decksRequiredCopies(usage.requiredQuantity))
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                    if !usage.usesExactPrinting {
                        Text(L10n.CardDetail.decksEquivalentPrinting)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                }
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(appTheme.palette.textSecondary)
        }
        .padding(.vertical, PTLSpacing.sm)
        .contentShape(Rectangle())
    }
}

#Preview {
    NavigationStack {
        CardDeckUsageSection(
            usages: [
                CardDeckUsage(
                    deck: Deck(name: "Charizard ex"),
                    requiredQuantity: 4,
                    usesExactPrinting: true
                ),
                CardDeckUsage(
                    deck: Deck(name: "Gardevoir ex"),
                    requiredQuantity: 3,
                    usesExactPrinting: false
                )
            ]
        ) { deck in
            Text(verbatim: deck.name)
        }
        .padding(PTLSpacing.md)
    }
}

#Preview("Empty") {
    CardDeckUsageSection(usages: []) { deck in
        Text(verbatim: deck.name)
    }
    .padding(PTLSpacing.md)
}
