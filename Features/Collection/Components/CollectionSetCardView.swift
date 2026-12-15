import PokeTrainerLabDomain
import SwiftUI

struct CollectionSetCardView: View {
    @Environment(\.appTheme) private var theme
    let summary: CollectionSetSummary
    private var cardSet: CardSet {
        summary.cardSet
    }

    private var owned: Int {
        summary.ownershipSummary?.ownedRegularSlotsCount ?? 0
    }

    private var total: Int {
        summary.metadata?.regularSlotsCount ?? cardSet.recordsCount
    }

    var body: some View {
        Group {
            if theme == .album {
                VStack(alignment: .leading, spacing: PTLSpacing.md) {
                    logoIcon
                        .frame(maxWidth: .infinity)
                        .frame(height: 100)
                        .padding(PTLSpacing.sm)
                        .background(theme.palette.tint, in: RoundedRectangle(cornerRadius: 16))
                    details
                    progress
                }
            } else {
                HStack(spacing: PTLSpacing.md) {
                    logoIcon.frame(width: theme == .arena ? 62 : 86, height: 64)
                    VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                        details
                        progress
                    }
                    if theme == .arena {
                        Text(completion, format: .percent.precision(.fractionLength(0)))
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(theme.palette.accent)
                    }
                }
            }
        }
        .padding(PTLSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.palette.surface, in: RoundedRectangle(cornerRadius: theme.cornerRadius))
        .accessibilityElement(children: .combine)
    }

    private var completion: Double {
        total > 0 ? min(1, Double(owned) / Double(total)) : 0
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
            Text(cardSet.name)
                .font(theme == .album ? .headline : .subheadline.weight(.semibold))
                .foregroundStyle(PTLColors.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            Text(verbatim: "\(owned) / \(total)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(PTLColors.secondaryText)
        }
    }

    private var progress: some View {
        ProgressView(value: completion)
            .tint(theme.palette.accent)
    }

    private var logoIcon: some View {
        CachedAsyncImage(url: imageURL(from: cardSet.logoURL ?? cardSet.symbolURL)) { phase in
            if case let .success(image) = phase {
                image.resizable().scaledToFit()
            } else {
                Image(systemName: "rectangle.stack")
                    .font(.largeTitle.weight(.ultraLight))
                    .foregroundStyle(theme.palette.accent.opacity(0.6))
            }
        }
    }

    private func imageURL(from raw: String?) -> URL? {
        guard let raw, !raw.isEmpty else { return nil }
        let hasExtension = [".webp", ".png", ".jpg", ".jpeg"].contains(where: raw.hasSuffix)
        return URL(string: hasExtension ? raw : raw + ".webp")
    }
}

#Preview("Light") {
    CollectionSetCardView(summary: .preview)
        .frame(width: 160)
        .padding()
}

#Preview("Dark") {
    CollectionSetCardView(summary: .preview)
        .frame(width: 160)
        .padding()
        .preferredColorScheme(.dark)
}

private extension CollectionSetSummary {
    static let preview = CollectionSetSummary(
        cardSet: CardSet(
            id: "me3_it-IT",
            code: "me3",
            name: "Obsidian Flames",
            abbreviation: "OBF",
            language: CardLanguage.appDefault,
            recordsCount: 225,
            resourcePath: "v0.1.9/me3.json",
            hash: "hash",
            logoURL: nil,
            symbolURL: nil,
            seriesID: "sv",
            sortOrder: 0
        ),
        metadata: ExpansionComputedMetadata(
            setID: "me3_it-IT",
            setHash: "hash",
            regularSlotsCount: 225,
            masterVariantsCount: 225,
            releaseDate: nil
        )
    )
}
