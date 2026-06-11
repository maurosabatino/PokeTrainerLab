import SwiftUI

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

                HStack(spacing: PTLSpacing.xs) {
                    PTLBadge(cardSet.abbreviation)

                    Text(metadataText)
                        .font(.subheadline)
                        .foregroundStyle(PTLColors.secondaryText)
                        .lineLimit(1)
                }
            }

            Spacer()

            trailingIcon
        }
        .padding(PTLSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: PTLCornerRadius.xl))
        .overlay {
            RoundedRectangle(cornerRadius: PTLCornerRadius.xl)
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
            return "\(cardSet.recordsCount) record"
        }

        return "\(metadata.regularSlotsCount) slot · \(metadata.masterVariantsCount) varianti"
    }

    private var cardBackground: some ShapeStyle {
        LinearGradient(
            colors: [
                PTLColors.binderGradientStart,
                PTLColors.binderGradientEnd,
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

            Image(systemName: "rectangle.stack.fill")
                .font(.title3.weight(.semibold))
                .foregroundStyle(PTLColors.iconTileForeground)
        }
        .frame(width: 52, height: 52)
    }

    private var trailingIcon: some View {
        Image(systemName: "chevron.right")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(PTLColors.secondaryText)
    }
}

#Preview {
    CollectionSetCardView(
        summary: CollectionSetSummary(
            cardSet: CardSet(
                id: "me3_it-IT",
                code: "me3",
                name: "Megaevoluzione - Equilibrio Perfetto",
                abbreviation: "POR",
                language: CardLanguage(identifier: "it-IT"),
                recordsCount: 203,
                resourcePath: "v0.1.9.12/me3.it-IT.json",
                hash: "hash"
            ),
            metadata: ExpansionComputedMetadata(
                setID: "me3_it-IT",
                setHash: "hash",
                regularSlotsCount: 88,
                masterVariantsCount: 203,
                releaseDate: nil
            )
        )
    )
    .padding()
}
