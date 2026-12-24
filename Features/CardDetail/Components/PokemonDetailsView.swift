import SwiftUI
import PokeTrainerLabDomain

struct PokemonDetailsView: View {
    let details: PokemonDetails

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.CardDetail.pokemonDetailsTitle)
                .font(.headline)

            if let stage = details.stage {
                row(title: L10n.CardDetail.stage, value: stage)
            }

            if let hp = details.hp {
                row(title: L10n.CardDetail.hp, value: String(hp))
            }

            if !details.types.isEmpty {
                row(
                    title: L10n.CardDetail.type,
                    value: details.types.map(\.displayName).joined(separator: ", ")
                )
            }

            if let weakness = details.weakness {
                row(title: L10n.CardDetail.weakness, value: weaknessDisplayText(weakness))
            }

            if let retreatCost = details.retreatCost {
                row(title: L10n.CardDetail.retreat, value: String(retreatCost))
            }
        }
        .padding()
        .background(.gray.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func row(
        title: String,
        value: String
    ) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(.secondary)

            Spacer()

            Text(value)
                .fontWeight(.semibold)
        }
        .font(.subheadline)
    }

    private func weaknessDisplayText(_ weakness: CardWeakness) -> String {
        let types = weakness.types.map(\.displayName).joined(separator: ", ")
        let operatorSymbol = weakness.operatorSymbol ?? ""
        let amount = weakness.amount.map(String.init) ?? ""

        return [types, operatorSymbol + amount]
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}

extension EnergyType {
    var displayName: String {
        switch self {
        case .grass:
            "Grass"
        case .fire:
            "Fire"
        case .water:
            "Water"
        case .lightning:
            "Lightning"
        case .psychic:
            "Psychic"
        case .fighting:
            "Fighting"
        case .darkness:
            "Darkness"
        case .metal:
            "Metal"
        case .dragon:
            "Dragon"
        case .fairy:
            "Fairy"
        case .colorless:
            "Colorless"
        case .unknown:
            "Unknown"
        }
    }
}
