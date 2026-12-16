import PokeTrainerLabDomain
import SwiftUI

struct HomeHeroView: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let kicker: String
    let title: String
    let subtitle: String
    let cards: [PokemonCard]
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if !dynamicTypeSize.isAccessibilitySize {
                    HStack(alignment: .center, spacing: PTLSpacing.sm) {
                        copy.frame(maxWidth: .infinity, alignment: .leading)
                        artwork.frame(width: theme == .album ? 145 : 112, height: theme == .album ? 190 : 160)
                    }
                } else {
                    VStack(alignment: .leading, spacing: PTLSpacing.md) {
                        copy
                        artwork.frame(maxWidth: .infinity).frame(height: 160)
                    }
                }
            }
            .padding(PTLSpacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                LinearGradient(
                    colors: [theme.palette.hero, theme.palette.hero.opacity(0.88)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
            .clipShape(RoundedRectangle(cornerRadius: theme.cornerRadius))
            .contentShape(RoundedRectangle(cornerRadius: theme.cornerRadius))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private var copy: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.md) {
            Text(kicker.uppercased())
                .font(.caption2.weight(.semibold))
                .tracking(1.5)
                .foregroundStyle(theme.palette.heroSecondary)
            Text(title)
                .font(.system(.title, design: theme == .album ? .rounded : .default).weight(.bold))
                .foregroundStyle(theme.palette.heroText)
                .fixedSize(horizontal: false, vertical: true)
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(theme.palette.heroSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Label(actionTitle, systemImage: "arrow.up.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(theme.palette.heroText)
                .padding(.horizontal, PTLSpacing.sm)
                .padding(.vertical, PTLSpacing.xs)
                .background(theme.palette.heroText.opacity(0.12), in: Capsule())
        }
    }

    private var artwork: some View {
        ZStack {
            if cards.isEmpty {
                Image(systemName: theme.systemImage)
                    .font(.system(size: 62, weight: .ultraLight))
                    .foregroundStyle(theme.palette.heroText.opacity(0.5))
            } else {
                ForEach(Array(cards.prefix(theme == .arena ? 1 : 3).enumerated()), id: \.element.id) { index, card in
                    CardThumbnailImageView(card: card)
                        .frame(width: theme == .album ? 106 : 90, height: theme == .album ? 148 : 126)
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                        .rotationEffect(.degrees(reduceMotion ? 0 : angle(index)))
                        .offset(x: reduceMotion ? 0 : CGFloat(index - 1) * 14, y: CGFloat(index) * 5)
                        .shadow(color: PTLColors.cardThumbnailShadow, radius: 9, y: 8)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func angle(_ index: Int) -> Double {
        theme == .arena ? 0 : Double(index - 1) * (theme == .album ? 12 : 6)
    }
}
