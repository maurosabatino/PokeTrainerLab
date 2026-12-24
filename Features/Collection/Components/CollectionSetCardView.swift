import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

struct CollectionSetCardView: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let summary: CollectionSetSummary
    private var cardSet: CardSet {
        summary.cardSet
    }

    private var owned: Int {
        summary.ownershipSummary?.ownedRegularSlotsCount ?? 0
    }

    private var total: Int {
        summary.totalCount
    }

    var body: some View {
        Group {
            if theme == .album || dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: PTLSpacing.md) {
                    logoIcon
                        .frame(maxWidth: .infinity)
                        .frame(height: 100)
                        .padding(PTLSpacing.sm)
                        .background(theme.palette.accentSoft, in: RoundedRectangle(cornerRadius: theme.gridCardRadius))
                    details
                    progress
                }
            } else {
                HStack(spacing: PTLSpacing.md) {
                    logoIcon
                        .frame(width: 60, height: 44)
                        .padding(PTLSpacing.xs)
                        .background(theme.palette.accentSoft, in: RoundedRectangle(cornerRadius: theme.gridCardRadius))
                    VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                        details
                        progress
                    }
                    if theme == .arena, !dynamicTypeSize.isAccessibilitySize {
                        Text(completion, format: .percent.precision(.fractionLength(0)))
                            .font(.headline.weight(.semibold)).monospacedDigit()
                            .foregroundStyle(theme.palette.accentText)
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
            Text(cardSet.displayName)
                .font(PTLTypography.headline)
                .foregroundStyle(theme.palette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if let secondaryName = cardSet.secondaryName {
                Text(verbatim: secondaryName)
                    .font(.caption)
                    .foregroundStyle(theme.palette.textSecondary)
                    .lineLimit(1)
            }
            HStack(spacing: PTLSpacing.xs) {
                Text(verbatim: "\(owned) / \(total)")
                if cardSet.language == .japanese {
                    Text(verbatim: "JP")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(theme.palette.accentSoft, in: Capsule())
                }
            }
                .font(.caption.monospacedDigit())
                .foregroundStyle(theme.palette.textSecondary)
        }
    }

    private var progress: some View {
        ProgressView(value: completion)
            .tint(theme.palette.accent)
    }

    private var logoIcon: some View {
        SetBrandingView(cardSet: cardSet)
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
