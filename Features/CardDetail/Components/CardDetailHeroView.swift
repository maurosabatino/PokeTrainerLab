import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

struct CardDetailHeroView: View {
    @Environment(\.appTheme) private var theme
    let card: PokemonCard
    let variants: [PokemonCard]
    let copiesCount: (PokemonCard) -> Int
    let variantTitle: (PokemonCard) -> String
    let onThumbnailTapped: () -> Void

    var body: some View {
        Group {
            switch theme {
            case .album, .vetroProfondo, .notteHolo, .oceano, .tramonto:
                VStack(spacing: PTLSpacing.lg) {
                    thumbnail(width: 240)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, PTLSpacing.lg)
                        .background {
                            RoundedRectangle(cornerRadius: PTLCornerRadius.tabBar)
                                .fill(LinearGradient(
                                    colors: [theme.palette.accentSoft, PTLColors.holoCyan.opacity(0.12), theme.palette.accentSoft],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ))
                        }
                    cardInfo
                }
            case .studio, .editoriale, .foresta:
                VStack(alignment: .leading, spacing: PTLSpacing.lg) {
                    cardInfo
                    thumbnail(width: 190)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, PTLSpacing.md)
                        .background(theme.palette.accentSoft, in: RoundedRectangle(cornerRadius: theme.cornerRadius))
                }
            case .arena, .arcade:
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: PTLSpacing.md) {
                        thumbnail(width: 100)
                        cardInfo
                    }
                    VStack(alignment: .leading, spacing: PTLSpacing.md) {
                        thumbnail(width: 140)
                        cardInfo
                    }
                }
                .padding(PTLSpacing.md)
                .background(theme.palette.accentSoft, in: RoundedRectangle(cornerRadius: theme.cornerRadius))
            }
        }
    }

    private func thumbnail(width: CGFloat) -> some View {
        Button(action: onThumbnailTapped) {
            CardThumbnailImageView(card: card, bucket: .detail)
                .frame(width: width, height: width * 1.4)
                .clipShape(RoundedRectangle(cornerRadius: theme.gridCardRadius))
                .ptlShadow(.card)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.CardDetail.openFullscreen)
    }

    private var cardInfo: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            Text(verbatim: [card.cardType.italianName, card.pokemonDetails?.italianStage]
                .compactMap { $0 }.joined(separator: " · "))
                .font(.caption.weight(.semibold))
                .foregroundStyle(theme.palette.accentText)
            Text(card.name)
                .font(PTLTypography.largeTitle)
                .fixedSize(horizontal: false, vertical: true)
            Text(verbatim: "\(card.setAbbreviation) · \(card.collectorNumber.full)")
                .font(.subheadline)
                .foregroundStyle(theme.palette.textSecondary)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: PTLSpacing.xs) { badges }
                VStack(alignment: .leading, spacing: PTLSpacing.xs) { badges }
            }
            Label {
                Text(verbatim: "\(variants.reduce(0) { $0 + copiesCount($1) }) · \(L10n.CardDetail.ownedCopies)")
            } icon: {
                Image(systemName: "square.stack.fill")
            }
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .foregroundStyle(theme.palette.accentText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var badges: some View {
        if let rarity = card.rarity {
            PTLBadge(rarity.italianName)
        }
        if let foil = card.foil {
            PTLBadge(foil.italianTypeName)
        }
        if let mark = card.regulationMark {
            PTLBadge("Reg. \(mark)", foreground: theme.palette.accentText, background: theme.palette.accentSoft)
        }
    }
}

#Preview("Album") {
    CardDetailHeroView(
        card: TestPreviewFactory.card(), variants: [TestPreviewFactory.card()],
        copiesCount: { _ in 2 }, variantTitle: { _ in "Regular" }, onThumbnailTapped: {}
    )
    .padding()
    .environment(\.appTheme, .album)
}

#Preview("Studio") {
    CardDetailHeroView(
        card: TestPreviewFactory.card(), variants: [], copiesCount: { _ in 0 },
        variantTitle: { _ in "Regular" }, onThumbnailTapped: {}
    )
    .padding()
    .environment(\.appTheme, .studio)
}

#Preview("Arena") {
    CardDetailHeroView(
        card: TestPreviewFactory.card(), variants: [], copiesCount: { _ in 0 },
        variantTitle: { _ in "Regular" }, onThumbnailTapped: {}
    )
    .padding()
    .environment(\.appTheme, .arena)
}
