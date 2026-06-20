import SwiftUI
import PokeTrainerLabDomain

struct CardMetadataView: View {
    let card: PokemonCard

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.CardDetail.metadataTitle)
                .font(.headline)

            metadataRow(title: "Tipo", value: card.cardType.localizedName)
            metadataRow(title: "Lingua", value: card.language.identifier)
            metadataRow(title: "Set", value: card.setCode)
            metadataRow(title: "Numero", value: card.collectorNumber.full)

            if let regulationMark = card.regulationMark {
                metadataRow(title: "Regulation mark", value: regulationMark)
            }

            if let rarity = card.rarity {
                metadataRow(title: "Rarità", value: rarity.designation)
            }

            if let foil = card.foil {
                metadataRow(title: "Foil", value: foil.type)
            }

            if !card.ruleIdentity.marks.isEmpty {
                metadataRow(
                    title: "Rule marks",
                    value: card.ruleIdentity.marks
                        .map(\.localizedName)
                        .sorted()
                        .joined(separator: ", ")
                )
            }

            if !card.sourceMetadata.rawTags.isEmpty {
                metadataRow(
                    title: "Source tags",
                    value: card.sourceMetadata.rawTags.joined(separator: ", ")
                )
            }
        }
        .padding()
        .background(.gray.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func metadataRow(
        title: String,
        value: String
    ) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .foregroundStyle(.secondary)

            Spacer()

            Text(value)
                .fontWeight(.semibold)
                .multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
    }
}

private extension CardType {
    var localizedName: String {
        switch self {
        case .pokemon:
            String(localized: "card_type_pokemon")
        case .trainer:
            String(localized: "card_type_trainer")
        case .energy:
            String(localized: "card_type_energy")
        case .unknown:
            String(localized: "card_type_unknown")
        }
    }
}

private extension CardRuleMark {
    var localizedName: String {
        switch self {
        case .pokemonEx:
            String(localized: "rule_mark_pokemon_ex")
        case .megaPokemonEx:
            String(localized: "rule_mark_mega_pokemon_ex")
        case .pokemonV:
            String(localized: "rule_mark_pokemon_v")
        case .pokemonVMAX:
            String(localized: "rule_mark_pokemon_vmax")
        case .pokemonVSTAR:
            String(localized: "rule_mark_pokemon_vstar")
        case .pokemonGX:
            String(localized: "rule_mark_pokemon_gx")
        case .radiant:
            String(localized: "rule_mark_radiant")
        case .aceSpec:
            String(localized: "rule_mark_ace_spec")
        case .ancient:
            String(localized: "rule_mark_ancient")
        case .future:
            String(localized: "rule_mark_future")
        case .prismStar:
            String(localized: "rule_mark_prism_star")
        case let .unknown(value):
            value
        }
    }
}

private extension EnergyCardKind {
    var localizedName: String {
        switch self {
        case .basic:
            "Basic"
        case .special:
            "Special"
        case .unknown:
            "Unknown"
        }
    }
}
