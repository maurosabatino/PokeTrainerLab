import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import SwiftUI

/// Species imagery with the declared fallback chain for its
/// presentation: lightweight surfaces (list, evolution) load the small
/// front sprite first, detailed surfaces (hero, forms) the official
/// artwork first; then the other image, then the TCGDex card image
/// from the local catalog, then a neutral placeholder (offline with
/// nothing cached). Each step loads through `CachedAsyncImage`, so
/// only cells SwiftUI actually renders fetch an image, and the disk
/// cache serves repeats. Later steps mount only if the previous image
/// actually fails, never speculatively — list cells never download
/// the heavy official artwork unless the sprite is missing.
struct PokedexArtworkView: View {
    @Environment(\.appTheme) private var appTheme

    let artwork: PokedexArtwork
    var presentation: PokedexArtworkPresentation = .detailed
    /// Last-resort TCGDex card image (representative printing).
    var fallbackCard: PokemonCard?
    /// VoiceOver label, e.g. "Artwork di Charizard"; nil hides the
    /// image when the surrounding row already names the species.
    var accessibilityLabel: String?

    private var urlChain: [URL] { artwork.urlChain(for: presentation) }

    var body: some View {
        Group {
            if let url = urlChain.first {
                remoteImage(url: url) { secondOrCard }
            } else {
                cardOrPlaceholder
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel ?? "")
        .accessibilityHidden(accessibilityLabel == nil)
    }

    @ViewBuilder
    private var secondOrCard: some View {
        if urlChain.count > 1 {
            remoteImage(url: urlChain[1]) { cardOrPlaceholder }
        } else {
            cardOrPlaceholder
        }
    }

    @ViewBuilder
    private var cardOrPlaceholder: some View {
        if let fallbackCard {
            CardThumbnailImageView(card: fallbackCard)
        } else {
            placeholder
        }
    }

    private func remoteImage<Fallback: View>(
        url: URL,
        @ViewBuilder fallback: @escaping () -> Fallback
    ) -> some View {
        CachedAsyncImage(url: url) { phase in
            switch phase {
            case .empty:
                placeholder
            case let .success(image):
                image
                    .resizable()
                    .scaledToFit()
            case .failure:
                fallback()
            @unknown default:
                placeholder
            }
        }
    }

    private var placeholder: some View {
        RoundedRectangle(cornerRadius: appTheme.gridCardRadius)
            .fill(appTheme.palette.surfaceMuted)
            .overlay {
                Image(systemName: "pawprint.fill")
                    .font(.title3)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Type chip: colored dot + localized name on a soft fill. State is
/// never color alone — the name always carries the meaning.
struct PokedexTypeChip: View {
    @Environment(\.appTheme) private var appTheme

    let typeSlug: String

    var body: some View {
        HStack(spacing: PTLSpacing.xxs) {
            Circle()
                .fill(PokedexTypeStyle.color(for: typeSlug, palette: appTheme.palette))
                .frame(width: 8, height: 8)
            Text(L10n.Pokedex.typeName(slug: typeSlug))
                .font(PTLTypography.badge)
                .foregroundStyle(appTheme.palette.textPrimary)
        }
        .padding(.horizontal, PTLSpacing.sm)
        .padding(.vertical, PTLSpacing.xxs)
        .background(appTheme.palette.surface.opacity(0.72), in: Capsule())
    }
}

/// Type colors from existing `PTLColors` energy tokens where the TCG
/// has an equivalent, palette tokens otherwise — no raw colors. Used
/// for chip dots, stat bars and the detail hero gradient; text always
/// sits on palette surfaces, never directly on a saturated type color.
enum PokedexTypeStyle {
    static func color(for typeSlug: String?, palette: PTLColors.ThemePalette) -> Color {
        switch typeSlug {
        case "fire": PTLColors.energyFire
        case "water": PTLColors.energyWater
        case "electric": PTLColors.energyLightning
        case "grass", "bug": PTLColors.energyGrass
        case "psychic", "poison", "fairy": PTLColors.energyPsychic
        case "fighting", "ground", "rock": PTLColors.energyFighting
        case "dark", "ghost": PTLColors.energyDarkness
        case "steel": PTLColors.energyMetal
        case "dragon": PTLColors.energyDragon
        case "ice", "flying": palette.accent
        default: PTLColors.energyColorless
        }
    }

    /// Soft hero wash: primary type tint fading into the card surface,
    /// keeping `textPrimary` readable in light and dark.
    static func heroGradient(
        primaryType: String?,
        palette: PTLColors.ThemePalette
    ) -> LinearGradient {
        LinearGradient(
            colors: [
                color(for: primaryType, palette: palette).opacity(0.32),
                palette.accentSoft.opacity(0.55),
                palette.surface
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}
