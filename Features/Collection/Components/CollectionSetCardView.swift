import SwiftUI
import PokeTrainerLabDomain

struct CollectionSetCardView: View {
    let summary: CollectionSetSummary

    private var cardSet: CardSet {
        summary.cardSet
    }

    var body: some View {
        HStack(alignment: .center, spacing: PTLSpacing.md) {
            leadingIcon

            VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                Text(cardSet.name)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(PTLColors.primaryText)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                progressIndicator

                HStack(spacing: PTLSpacing.xs) {
                    Text(metadataText)
                        .font(.subheadline)
                        .foregroundStyle(PTLColors.secondaryText)
                        .lineLimit(1)
                }
            }

            Spacer()
            PTLBadge(cardSet.abbreviation)
            VStack(alignment: .trailing, spacing: PTLSpacing.xs) {
                trailingIcon
            }
        }
        .padding(PTLSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: PTLCornerRadius.xl))
        .overlay {
            RoundedRectangle(cornerRadius: PTLCornerRadius.lg)
                .strokeBorder(PTLColors.cardBorder, lineWidth: 1)
        }
    }

    private var metadataText: String {
        if let ownershipSummary = summary.ownershipSummary {
            return [
                "Regular \(ownershipSummary.ownedRegularSlotsCount)/\(ownershipSummary.totalRegularSlotsCount)",
                "Master \(ownershipSummary.ownedMasterVariantsCount)/\(ownershipSummary.totalMasterVariantsCount)"
            ]
            .joined(separator: " · ")
        }

        guard let metadata = summary.metadata else {
            // Show a placeholder while metadata preload is in flight or when the catalog
            // never resolved a count for this set; "0 record" would be misleading.
            return cardSet.recordsCount > 0 ? "\(cardSet.recordsCount) record" : "—"
        }

        return "\(metadata.regularSlotsCount) slot · \(metadata.masterVariantsCount) varianti"
    }

    @ViewBuilder
    private var progressIndicator: some View {
        if let ownedSlotsCount = summary.ownershipSummary?.ownedRegularSlotsCount,
           let totalSlotsCount = summary.metadata?.regularSlotsCount
        {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(L10n.Collection.progressOwned)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(verbatim: "\(ownedSlotsCount)/\(totalSlotsCount)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                ProgressView(value: Double(ownedSlotsCount), total: Double(totalSlotsCount))
                    .progressViewStyle(.linear)
                    .tint(PTLColors.accent)
            }
        }
    }

    private var cardBackground: some ShapeStyle {
        LinearGradient(
            colors: [
                PTLColors.cardBackground
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var leadingIcon: some View {
        ZStack {
            RoundedRectangle(cornerRadius: PTLCornerRadius.lg)
                .fill(PTLColors.iconTileBackground)

            if let logoURL = imageURL(from: cardSet.logoURL) {
                CachedAsyncImage(url: logoURL) { phase in
                    if case let .success(image) = phase {
                        image.resizable().scaledToFit()
                    } else {
                        symbolIconOrPlaceholder
                    }
                }
                .padding(PTLSpacing.xs)
            } else {
                symbolIconOrPlaceholder
            }
        }
        .frame(width: 52, height: 52)
    }

    @ViewBuilder
    private var symbolIconOrPlaceholder: some View {
        if let symbolURL = imageURL(from: cardSet.symbolURL) {
            CachedAsyncImage(url: symbolURL) { phase in
                if case let .success(image) = phase {
                    image.resizable().scaledToFit().padding(PTLSpacing.xs)
                } else {
                    setIconPlaceholder
                }
            }
        } else {
            setIconPlaceholder
        }
    }

    // TCGDex CDN logo/symbol base paths need ".webp" to serve the actual image.
    // Existing DB rows may lack the extension; new rows have it from the mapper.
    private func imageURL(from urlString: String?) -> URL? {
        guard let raw = urlString, !raw.isEmpty else { return nil }
        let known = [".webp", ".png", ".jpg", ".jpeg"]
        let withExtension = known.contains(where: raw.hasSuffix) ? raw : raw + ".webp"
        return URL(string: withExtension)
    }

    private var setIconPlaceholder: some View {
        Image(systemName: "rectangle.stack.fill")
            .font(.title3.weight(.semibold))
            .foregroundStyle(PTLColors.iconTileForeground)
    }

    private var trailingIcon: some View {
        Image(systemName: "chevron.right")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(PTLColors.secondaryText)
    }
}

#Preview("Light") {
    CollectionSetCardView(summary: .preview)
        .padding()
}

#Preview("Dark") {
    CollectionSetCardView(summary: .preview)
        .padding()
        .preferredColorScheme(.dark)
}

private extension CollectionSetSummary {
    static let preview = CollectionSetSummary(
        cardSet: CardSet(
            id: "me3_it-IT",
            code: "me3",
            name: "Equilibrio Perfetto",
            abbreviation: "POR",
            language: CardLanguage.appDefault,
            recordsCount: 203,
            resourcePath: "v0.1.9.12/me3.it-IT.json",
            hash: "hash",
            logoURL: nil,
            symbolURL: nil,
            seriesID: "sv",
            sortOrder: 0
        ),
        metadata: ExpansionComputedMetadata(
            setID: "me3_it-IT",
            setHash: "hash",
            regularSlotsCount: 88,
            masterVariantsCount: 203,
            releaseDate: nil
        )
    )
}
