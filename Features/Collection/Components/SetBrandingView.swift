import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import SwiftUI

/// Set branding for collection cells. International sets show their
/// logo chain. Japanese sets almost never have a logo on TCGDex and
/// the old series-logo fallback made every JP tile identical, so
/// they get a typographic tile instead: set code as the artwork,
/// with the set symbol beside it when upstream publishes one
/// (neo era). Distinct at a glance, zero network when no symbol.
struct SetBrandingView: View {
    @Environment(\.appTheme) private var theme
    let cardSet: CardSet

    var body: some View {
        if cardSet.language == .japanese, cardSet.logoURL == nil {
            typographicTile
        } else {
            CachedAsyncImage(urls: cardSet.brandingURLCandidates, bucket: .thumbnail) { phase in
                if case let .success(image) = phase {
                    image.resizable().scaledToFit()
                } else if cardSet.language == .japanese {
                    typographicTile
                } else {
                    Image(systemName: "rectangle.stack")
                        .font(.title2.weight(.ultraLight))
                        .foregroundStyle(theme.palette.accentText.opacity(0.7))
                }
            }
        }
    }

    private var typographicTile: some View {
        HStack(spacing: PTLSpacing.xs) {
            if let symbolURL = cardSet.symbolURL.flatMap({ URL(string: $0) }) {
                CachedAsyncImage(url: symbolURL, bucket: .thumbnail) { phase in
                    if case let .success(image) = phase {
                        image.resizable().scaledToFit()
                    }
                }
                .frame(width: 26, height: 26)
            }
            Text(verbatim: cardSet.code.uppercased())
                .font(.title3.weight(.heavy).monospaced())
                .foregroundStyle(theme.palette.accentText)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .accessibilityHidden(true)
    }
}
