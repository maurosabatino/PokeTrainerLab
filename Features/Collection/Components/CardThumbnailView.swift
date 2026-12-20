import SwiftUI
import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem

struct CardThumbnailView: View {
    let card: PokemonCard

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            cardImage

            VStack(alignment: .leading, spacing: 4) {
                Text(card.name)
                    .font(.caption)
                    .fontWeight(.semibold)
                    .lineLimit(2, reservesSpace: true)

                Text(card.collectorNumber.full)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1, reservesSpace: true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(card.name), \(card.collectorNumber.full)")
    }

    private var cardImage: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12)
                .fill(.gray.opacity(0.12))

            if let url = card.images.front {
                CachedAsyncImage(url: url, bucket: .thumbnail) { phase in
                    switch phase {
                    case .empty:
                        ProgressView()

                    case let .success(image):
                        image
                            .resizable()
                            .scaledToFit()

                    case .failure:
                        placeholder

                    @unknown default:
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .aspectRatio(0.716, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .ptlCardArtworkShadow()
    }

    private var placeholder: some View {
        Image(systemName: "rectangle.stack")
            .font(.title2)
            .foregroundStyle(.secondary)
    }
}

#Preview {
    CardThumbnailView(
        card: PokemonCard(
            id: "preview-card",
            identity: CardIdentity(
                variantID: "preview-card",
                functionalCardID: "tcgl_archetype_preview",
                deckLimitID: "decklimit_pokemon_spinarak_it-IT",
                localizedNameKey: "localized_pokemon_spinarak_it-IT",
                archetypeID: "preview"
            ),
            name: "Spinarak",
            cardType: .pokemon,
            language: CardLanguage.appDefault,
            setCode: "me3",
            setAbbreviation: "MEE",
            setIcon: nil,
            regulationMark: "I",
            collectorNumber: CollectorNumber(
                full: "001/182",
                numerator: "001",
                denominator: "182",
                numeric: 1
            ),
            rarity: CardRarity(
                designation: "COMMON",
                icon: nil
            ),
            foil: nil,
            ruleIdentity: CardRuleIdentity(),
            sourceMetadata: CardSourceMetadata(
                provider: .malie,
                rawTags: [],
                rawSubtype: nil
            ),
            images: CardImages(
                front: nil,
                foil: nil,
                etch: nil
            ),
            pokemonDetails: PokemonDetails(
                stage: "BASIC",
                stageText: nil,
                hp: 70,
                types: [.grass],
                weakness: nil,
                retreatCost: 1
            ),
            trainerDetails: nil,
            energyDetails: nil,
            rules: []
        )
    )
    .frame(width: 120)
    .padding()
}
