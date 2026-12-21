import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// Home B hero: the active deck with the real artwork of its main
/// card (see `HomeDashboardBuilder.mainCard`), loaded through
/// `CachedAsyncImage`. Without a deck it is an honest empty state
/// pointing at deck creation, with no borrowed artwork.
struct HomeActiveDeckHeroView: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let deck: Deck?
    let mainCard: PokemonCard?
    let ownedCount: Int
    let totalCount: Int
    let format: DeckFormat
    let isValid: Bool
    let validationIssueCount: Int
    let missingCopies: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: PTLSpacing.md) {
                        copy
                        artwork
                            .frame(maxWidth: .infinity)
                            .frame(height: 180)
                    }
                } else {
                    HStack(alignment: .center, spacing: PTLSpacing.md) {
                        copy.frame(maxWidth: .infinity, alignment: .leading)
                        artwork.frame(width: 112, height: 156)
                    }
                }
            }
            .padding(PTLSpacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { PTLGradient.hero(for: theme) }
            .clipShape(RoundedRectangle(cornerRadius: theme.cornerRadius))
            .contentShape(RoundedRectangle(cornerRadius: theme.cornerRadius))
            .ptlShadow(.subtle)
        }
        .buttonStyle(PTLPressedButtonStyle())
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(L10n.Appearance.openDecks)
        .accessibilityIdentifier("home.hero.activeDeck")
    }

    private var accessibilityLabel: String {
        guard let deck else { return L10n.Appearance.startDeck }
        return L10n.Home.Dashboard.heroAccessibility(
            deckName: deck.name, owned: ownedCount, total: totalCount
        )
    }

    @ViewBuilder
    private var copy: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            Text(L10n.Appearance.activeDeck.uppercased())
                .font(PTLTypography.overline)
                .tracking(1.5)
                .foregroundStyle(theme.palette.heroSecondary)
            if let deck {
                Text(deck.name)
                    .font(PTLTypography.title2)
                    .foregroundStyle(theme.palette.heroText)
                    .fixedSize(horizontal: false, vertical: true)
                if let mainCard {
                    Text(mainCard.name)
                        .font(.subheadline)
                        .foregroundStyle(theme.palette.heroSecondary)
                } else {
                    Text(L10n.Home.Dashboard.heroArtworkUnavailable)
                        .font(.subheadline)
                        .foregroundStyle(theme.palette.heroSecondary)
                }
                Text(L10n.Home.Dashboard.deckProgress(owned: ownedCount, total: totalCount))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(theme.palette.heroSecondary)
                ProgressView(
                    value: Double(ownedCount),
                    total: Double(max(1, totalCount))
                )
                .tint(theme.palette.accent)
                badges
            } else {
                Text(L10n.Appearance.startDeck)
                    .font(PTLTypography.title2)
                    .foregroundStyle(theme.palette.heroText)
                    .fixedSize(horizontal: false, vertical: true)
                Text(L10n.Home.Dashboard.heroEmptyMessage)
                    .font(.subheadline)
                    .foregroundStyle(theme.palette.heroSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Label(L10n.Appearance.openDecks, systemImage: "arrow.up.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(theme.palette.heroText)
                .padding(.horizontal, PTLSpacing.sm)
                .padding(.vertical, PTLSpacing.xs)
                .background(theme.palette.heroText.opacity(0.12), in: Capsule())
        }
    }

    @ViewBuilder
    private var badges: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: PTLSpacing.xs) { badgeRow }
            VStack(alignment: .leading, spacing: PTLSpacing.xs) { badgeRow }
        }
    }

    @ViewBuilder
    private var badgeRow: some View {
        PTLBadge(format.displayName)
        if isValid {
            PTLBadge(
                L10n.Decks.Detail.validDeck,
                foreground: theme.palette.successText,
                background: theme.palette.successSoft
            )
        } else {
            PTLBadge(
                L10n.Home.validationIssues(validationIssueCount),
                foreground: theme.palette.warning,
                background: theme.palette.warningSoft
            )
        }
        if missingCopies > 0 {
            PTLBadge(L10n.Appearance.missing(missingCopies))
        }
    }

    @ViewBuilder
    private var artwork: some View {
        if deck != nil, let url = mainCard?.images.front {
            CachedAsyncImage(url: url, bucket: .detail) { phase in
                switch phase {
                case let .success(image):
                    image
                        .resizable()
                        .scaledToFit()
                case .empty:
                    artworkPlaceholder(isLoading: true)
                case .failure:
                    artworkPlaceholder(isLoading: false)
                @unknown default:
                    artworkPlaceholder(isLoading: false)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: theme.gridCardRadius))
            .shadow(color: theme.palette.shadowInk.opacity(0.08), radius: 9, y: 8)
            .accessibilityHidden(true)
        } else {
            artworkPlaceholder(isLoading: false)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func artworkPlaceholder(isLoading: Bool) -> some View {
        if isLoading {
            RoundedRectangle(cornerRadius: theme.gridCardRadius)
                .fill(theme.palette.surfaceMuted)
                .ptlShimmer()
        } else {
            RoundedRectangle(cornerRadius: theme.gridCardRadius)
                .fill(theme.palette.surfaceMuted)
                .overlay {
                    Image(systemName: "square.stack.3d.up")
                        .font(.system(size: 44, weight: .ultraLight))
                        .foregroundStyle(theme.palette.heroSecondary)
                }
        }
    }
}

/// Front door to personal collection. Catalog counts stay independent of
/// artwork availability; all decorative colors come from the selected theme.
struct HomeCollectionHeroView: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let artwork: URL?
    let owned: Int
    let total: Int
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: theme.cornerRadius)
        Button(action: action) {
            Group {
                if let artwork {
                    CachedAsyncImage(url: artwork, bucket: .detail) { phase in
                        if case let .success(image) = phase {
                            composition(image: image)
                        } else {
                            composition()
                        }
                    }
                } else {
                    composition()
                }
            }
            .background { PTLGradient.hero(for: theme) }
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(PTLPressedButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home.myCollection")
    }

    private func composition(image: Image? = nil) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            Text(L10n.MyCollection.title)
                .font(.title.weight(.semibold))
                .foregroundStyle(theme.palette.heroText)
                .fixedSize(horizontal: false, vertical: true)
            if total > 0 {
                Text(verbatim: "\(owned.formatted()) / \(total.formatted())")
                    .font(.title2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(theme.palette.heroText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(L10n.MyCollection.setProgress(owned: owned, total: total))
                Text(L10n.Appearance.loadedCatalog)
                    .font(.footnote)
                    .foregroundStyle(theme.palette.heroSecondary)
            }
            Text(L10n.MyCollection.entrySubtitle)
                .font(.footnote)
                .foregroundStyle(theme.palette.heroSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.trailing, dynamicTypeSize.isAccessibilitySize ? 48 : 82)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: 168, alignment: .bottomLeading)
        .padding(PTLSpacing.screen)
        .background(alignment: .trailing) {
            if let image, !dynamicTypeSize.isAccessibilitySize {
                GeometryReader { proxy in
                    image.resizable().scaledToFill()
                        .frame(width: proxy.size.width * 0.62, height: proxy.size.height)
                        .clipped()
                        .mask {
                            LinearGradient(
                                stops: [
                                    .init(color: .clear, location: 0),
                                    .init(color: .black.opacity(0.35), location: 0.52),
                                    .init(color: .black, location: 1)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .overlay {
                    LinearGradient(
                        stops: [
                            .init(color: theme.palette.heroEnd, location: 0),
                            .init(color: theme.palette.heroEnd.opacity(0.94), location: 0.52),
                            .init(color: theme.palette.heroEnd.opacity(0.76), location: 0.68),
                            .init(color: .clear, location: 1)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                }
                .accessibilityHidden(true)
            }
        }
        .overlay(alignment: .topTrailing) {
            Image(systemName: "arrow.up.right")
                .font(.headline)
                .foregroundStyle(theme.palette.heroText)
                .padding(PTLSpacing.sm)
                .background(theme.palette.hero, in: Circle())
                .padding(PTLSpacing.md)
                .accessibilityHidden(true)
        }
    }
}
