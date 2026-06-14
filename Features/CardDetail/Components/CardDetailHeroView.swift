import SwiftUI

struct CardDetailHeroView: View {
    let card: PokemonCard
    let variants: [PokemonCard]
    let copiesCount: (PokemonCard) -> Int
    let variantTitle: (PokemonCard) -> String
    let onThumbnailTapped: () -> Void

    @State private var isFavorite = false

    var body: some View {
        HStack(alignment: .top, spacing: PTLSpacing.md) {
            thumbnailButton
            cardInfo
        }
        .padding(PTLSpacing.md)
    }

    // MARK: - Thumbnail

    private var thumbnailButton: some View {
        Button(action: onThumbnailTapped) {
            ZStack(alignment: .topTrailing) {
                CardThumbnailImageView(card: card)
                    .frame(width: 100, height: 140)
                    .shadow(color: PTLColors.cardThumbnailShadow, radius: 8, y: 4)

                Button {
                    isFavorite.toggle()
                } label: {
                    Image(systemName: isFavorite ? "heart.fill" : "heart")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isFavorite ? .red : .white)
                        .padding(5)
                        .background(.black.opacity(0.3))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .offset(x: -4, y: 4)
                .accessibilityLabel(isFavorite ? L10n.CardDetail.removeFromFavorites : L10n.CardDetail.addToFavorites)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.CardDetail.openFullscreen)
    }

    // MARK: - Card info

    private var cardInfo: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            typeStageLabel
            Text(card.name)
                .font(.title3.bold())
                .foregroundStyle(PTLColors.primaryText)
                .lineLimit(2)
            Text(verbatim: "\(card.setCode.uppercased()) · \(card.collectorNumber.full)")
                .font(.caption)
                .foregroundStyle(PTLColors.secondaryText)
            badgesRow
            ownershipSummaryRow
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var typeStageLabel: some View {
        HStack(spacing: 4) {
            Text(card.cardType.italianName)
            if let stage = card.pokemonDetails?.italianStage {
                Text("·")
                Text(stage)
            }
        }
        .font(.caption)
        .foregroundStyle(PTLColors.secondaryText)
    }

    private var badgesRow: some View {
        HStack(spacing: PTLSpacing.xxs) {
            if let rarity = card.rarity {
                PTLBadge(rarity.italianName)
            }
            if let foil = card.foil {
                PTLBadge(
                    foil.italianTypeName,
                    foreground: PTLColors.variantBadgeText,
                    background: PTLColors.variantBadgeBackground
                )
            }
            if let mark = card.regulationMark {
                PTLBadge(
                    "Reg. \(mark)",
                    foreground: PTLColors.secondaryText,
                    background: Color(.secondarySystemFill)
                )
            }
        }
    }

    // MARK: - Ownership summary

    private var ownershipSummaryRow: some View {
        HStack(spacing: PTLSpacing.sm) {
            ownershipCell(label: "Totali", count: totalCopies)
            ForEach(Array(variants.enumerated()), id: \.offset) { _, variant in
                ownershipCell(label: variantTitle(variant), count: copiesCount(variant))
            }
        }
    }

    private func ownershipCell(label: String, count: Int) -> some View {
        VStack(spacing: 1) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(PTLColors.secondaryText)
            Text(count, format: .number)
                .font(.caption.monospacedDigit().bold())
                .foregroundStyle(count > 0 ? PTLColors.primaryText : PTLColors.secondaryText)
        }
    }

    private var totalCopies: Int {
        variants.reduce(0) { $0 + copiesCount($1) }
    }
}
