import SwiftUI
import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem

/// Opening-hand simulation for the deck: shuffle, draw 7, re-run with one
/// tap, then draw further cards from the same shuffled deck. Mulligan is
/// only flagged when the hand certainly has no Basic Pokémon; ambiguous
/// catalog stages get an explicit note instead (see `HandSimulation`).
struct DeckHandSimulatorSection: View {
    @Environment(\.appTheme) private var appTheme
    let simulation: HandSimulation?
    let onReshuffle: () -> Void
    let onDrawNext: () -> Void

    var body: some View {
        if let simulation {
            Section {
                if simulation.hand.isEmpty {
                    Text(L10n.Decks.HandSimulator.emptyDeck)
                        .foregroundStyle(appTheme.palette.textSecondary)
                } else {
                    statusRow(simulation)
                    ForEach(simulation.groupedHand) { group in
                        handRow(group)
                    }
                    LabeledContent(L10n.Decks.HandSimulator.cardsInHand) {
                        Text(verbatim: "\(simulation.hand.count)")
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                    LabeledContent(L10n.Decks.HandSimulator.cardsInDeck) {
                        Text(verbatim: "\(simulation.remainingDeck.count)")
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                }

                Button(action: onReshuffle) {
                    Label(L10n.Decks.HandSimulator.reshuffle, systemImage: "arrow.shuffle")
                }
                Button(action: onDrawNext) {
                    Label(L10n.Decks.HandSimulator.drawNext, systemImage: "rectangle.stack.badge.plus")
                }
                .disabled(!simulation.canDrawNext)
            } header: {
                Text(L10n.Decks.HandSimulator.section)
            } footer: {
                Text(L10n.Decks.HandSimulator.assumption)
            }
        }
    }

    @ViewBuilder
    private func statusRow(_ simulation: HandSimulation) -> some View {
        if simulation.isMulligan {
            Label(L10n.Decks.HandSimulator.mulligan, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(appTheme.palette.warning)
        } else if simulation.basicStatusIsAmbiguous {
            Label(L10n.Decks.HandSimulator.ambiguousBasic, systemImage: "questionmark.circle.fill")
                .foregroundStyle(appTheme.palette.textSecondary)
        } else {
            Label(
                "\(L10n.Decks.HandSimulator.basicInHand): \(simulation.basicPokemonCount)",
                systemImage: "checkmark.seal.fill"
            )
            .foregroundStyle(appTheme.palette.success)
        }
    }

    private func handRow(_ group: SimulatedHandCardGroup) -> some View {
        HStack {
            Text(verbatim: "\(group.count)x")
                .foregroundStyle(appTheme.palette.textSecondary)
                .frame(width: 28, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(group.card.name)
                    .foregroundStyle(appTheme.palette.textPrimary)
                if !group.card.setAbbreviation.isEmpty || !group.card.collectorNumber.isEmpty {
                    Text(verbatim: "\(group.card.setAbbreviation) \(group.card.collectorNumber)")
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
            }
            if group.card.basicStatus == .basic {
                Spacer()
                Text(L10n.Decks.HandSimulator.basicBadge)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(appTheme.palette.accentText)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(appTheme.palette.accentSoft)
                    .clipShape(Capsule())
            }
        }
    }
}

#Preview {
    DeckHandSimulatorSectionPreview()
}

private struct DeckHandSimulatorSectionPreview: View {
    @State private var simulation: HandSimulation?

    var body: some View {
        List {
            DeckHandSimulatorSection(
                simulation: simulation,
                onReshuffle: { simulation = Self.makeSimulation() },
                onDrawNext: { simulation = simulation?.drawingNext() }
            )
        }
        .task {
            if simulation == nil {
                simulation = Self.makeSimulation()
            }
        }
    }

    private static func makeSimulation() -> HandSimulation {
        let deck = Deck(name: "Preview", cards: [
            DeckCard(variantID: "p1", functionalCardID: "fn", deckLimitID: "pikachu",
                     section: .pokemon, quantity: 4),
            DeckCard(variantID: "t1", functionalCardID: "fn", deckLimitID: "poffin",
                     section: .trainer, quantity: 4),
            DeckCard(variantID: "e1", functionalCardID: "fn", deckLimitID: "energy",
                     section: .energy, quantity: 52)
        ])
        var generator = SeededRandomNumberGenerator(seed: 42)
        return SimulateHandUseCase().execute(deck: deck, cardsByVariantID: [:], using: &generator)
    }
}
