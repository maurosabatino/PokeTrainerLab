import SwiftUI
import PokeTrainerLabDomain

struct CardMetadataView: View {
    let card: PokemonCard
    var flat = false
    let onOpenRelated: (CardDetailRelatedDestination) -> Void

    var body: some View {
        if flat {
            rows
        } else {
            rows
                .padding(16)
                .background(.gray.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
        }
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.CardDetail.metadataTitle)
                .font(.headline)

            metadataRow(title: L10n.CardDetail.type, value: card.cardType.localizedName)
            ForEach(Array(Set(card.pokemonDetails?.dexIDs ?? [])).sorted(), id: \.self) { dexID in
                metadataLink(
                    title: L10n.Pokedex.title,
                    value: PokedexSpeciesNames.name(
                        dexID: dexID,
                        languageCode: Bundle.main.preferredLocalizations.first ?? "en"
                    ) ?? L10n.Pokedex.dexNumberLabel(dexID),
                    destination: .pokemon(dexID),
                    identifier: "cardLens.pokemonLink.\(dexID)"
                )
            }
            metadataRow(title: L10n.CardDetail.language, value: card.language.identifier)
            metadataRow(title: L10n.CardDetail.set, value: card.setCode)
            metadataRow(title: L10n.CardDetail.number, value: card.collectorNumber.full)

            if let regulationMark = card.regulationMark {
                metadataRow(title: L10n.CardDetail.regulationMark, value: regulationMark)
            }

            if let rarity = CardPrintingPresentation.rarityLabel(for: card) {
                metadataRow(title: L10n.CardDetail.rarity, value: rarity)
            }

            if let illustrator = card.illustrator, !illustrator.normalizedForSearch.isEmpty {
                metadataLink(
                    title: L10n.CardDetail.lensIllustrator,
                    value: illustrator,
                    destination: .illustrator(illustrator),
                    identifier: "cardLens.illustratorLink"
                )
            }

            if let finish = CardPrintingPresentation.finishLabel(for: card) {
                metadataRow(title: L10n.MyCollection.Filter.finish, value: finish)
            }

            if !card.ruleIdentity.marks.isEmpty {
                metadataRow(
                    title: L10n.CardDetail.ruleMarks,
                    value: card.ruleIdentity.marks
                        .map(\.localizedName)
                        .sorted()
                        .joined(separator: ", ")
                )
            }

            if !card.sourceMetadata.rawTags.isEmpty {
                metadataRow(
                    title: L10n.CardDetail.sourceTags,
                    value: card.sourceMetadata.rawTags.joined(separator: ", ")
                )
            }
        }
        // The flat presentation must not clip the unpadded first/last rows.
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func metadataRow(title: String, value: String) -> some View {
        row(title: title) {
            Text(value)
                .fontWeight(.semibold)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func metadataLink(
        title: String,
        value: String,
        destination: CardDetailRelatedDestination,
        identifier: String
    ) -> some View {
        Button { onOpenRelated(destination) } label: {
            row(title: title) {
                HStack(spacing: 4) {
                    Text(value)
                        .fontWeight(.semibold)
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(.tint)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    private func row<Value: View>(title: String, @ViewBuilder value: () -> Value) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            value()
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
