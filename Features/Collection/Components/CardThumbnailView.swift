import SwiftUI
import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem

/// Generic artwork-first mosaic thumbnail (`PTLCardGridLayout`):
/// full-bleed card image, discreet info overlay, single shadow.
struct CardThumbnailView: View {
    @Environment(\.appTheme) private var appTheme
    let card: PokemonCard

    var body: some View {
        cardImage
            .overlay(alignment: .bottom) {
                PTLCardGridInfoOverlay {
                    VStack(alignment: .leading, spacing: PTLCardGridLayout.infoSpacing) {
                        Text(card.name)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(appTheme.palette.textPrimary)
                            .lineLimit(PTLCardGridLayout.nameLineLimit, reservesSpace: true)

                        Text(card.collectorNumber.full)
                            .font(.caption2)
                            .foregroundStyle(appTheme.palette.textSecondary)
                            .lineLimit(PTLCardGridLayout.metadataLineLimit, reservesSpace: true)
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(card.name), \(card.collectorNumber.full)")
    }

    private var cardImage: some View {
        ZStack {
            RoundedRectangle(cornerRadius: PTLCardGridLayout.artworkCornerRadius)
                .fill(appTheme.palette.accentSoft)

            if let url = card.images.front {
                CachedAsyncImage(url: url, bucket: .thumbnail) { phase in
                    switch phase {
                    case .empty:
                        RoundedRectangle(cornerRadius: PTLCardGridLayout.artworkCornerRadius)
                            .fill(appTheme.palette.accentSoft)
                            // static placeholder, no per-cell shimmer (slice J)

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
        .aspectRatio(PTLCardGridLayout.artworkAspectRatio, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: PTLCardGridLayout.artworkCornerRadius))
        .ptlCardArtworkShadow()
    }

    private var placeholder: some View {
        Image(systemName: "rectangle.stack")
            .font(.title2)
            .foregroundStyle(appTheme.palette.textSecondary)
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
