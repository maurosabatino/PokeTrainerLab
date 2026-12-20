import SwiftUI
import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem

/// Draw-probability analysis for one selected card of the deck: opening
/// hand plus turns 1-5, under the going-first / going-second convention
/// documented in `CalculateDrawProbabilityUseCase`.
struct DeckProbabilitySection: View {
    @Environment(\.appTheme) private var appTheme
    let options: [DeckProbabilityOption]
    @Binding var selectedDeckLimitID: String?
    @Binding var goingFirst: Bool
    let breakdown: DrawProbabilityBreakdown?

    var body: some View {
        if !options.isEmpty {
            Section {
                Picker(L10n.Decks.Probability.card, selection: $selectedDeckLimitID) {
                    ForEach(options) { option in
                        Text(verbatim: "\(option.name) (\(option.copies)x)")
                            .tag(Optional(option.deckLimitID))
                    }
                }

                Toggle(L10n.Decks.Probability.goingFirst, isOn: $goingFirst)

                if let breakdown {
                    LabeledContent(L10n.Decks.Probability.copiesInDeck) {
                        Text(verbatim: "\(breakdown.copiesInDeck)/\(breakdown.deckSize)")
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                    probabilityRow(
                        label: L10n.Decks.Probability.openingHand,
                        cardsSeen: CalculateDrawProbabilityUseCase.openingHandSize,
                        probability: breakdown.openingHandProbability
                    )
                    ForEach(breakdown.turns) { turn in
                        probabilityRow(
                            label: "\(L10n.Decks.Probability.turn) \(turn.turn)",
                            cardsSeen: turn.cardsSeen(goingFirst: goingFirst),
                            probability: turn.probability(goingFirst: goingFirst)
                        )
                    }
                }
            } header: {
                Text(L10n.Decks.Probability.section)
            } footer: {
                Text(L10n.Decks.Probability.assumption)
            }
        }
    }

    private func probabilityRow(label: String, cardsSeen: Int, probability: Double) -> some View {
        LabeledContent {
            HStack(spacing: 8) {
                Text(verbatim: "\(cardsSeen) \(L10n.Decks.Probability.cardsSeen)")
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
                Text(probability, format: .percent.precision(.fractionLength(1)))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(appTheme.palette.textPrimary)
            }
        } label: {
            Text(label)
        }
    }
}

#Preview {
    DeckProbabilitySectionPreview()
}

private struct DeckProbabilitySectionPreview: View {
    @State private var selectedDeckLimitID: String? = "poffin"
    @State private var goingFirst = true

    var body: some View {
        let deck = Deck(name: "Preview", cards: [
            DeckCard(variantID: "a1", functionalCardID: "fn", deckLimitID: "poffin",
                     section: .trainer, quantity: 4),
            DeckCard(variantID: "b1", functionalCardID: "fn", deckLimitID: "energy",
                     section: .energy, quantity: 56)
        ])
        List {
            DeckProbabilitySection(
                options: [
                    DeckProbabilityOption(deckLimitID: "poffin", name: "Buddy-Buddy Poffin", copies: 4),
                    DeckProbabilityOption(deckLimitID: "energy", name: "Basic Energy", copies: 56)
                ],
                selectedDeckLimitID: $selectedDeckLimitID,
                goingFirst: $goingFirst,
                breakdown: CalculateDrawProbabilityUseCase().breakdown(deck: deck, deckLimitID: "poffin")
            )
        }
    }
}
