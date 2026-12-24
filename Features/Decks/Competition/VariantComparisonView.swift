import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// A/B comparison of two variants: records side by side with sample sizes
/// and Wilson intervals, plus the list diff. Descriptive only — the copy
/// says so, and nothing here declares a winner.
struct VariantComparisonSectionView: View {
    @Environment(\.appTheme) private var appTheme
    let model: DeckCompetitionViewModel
    @State private var variantAID: DeckVariant.ID?
    @State private var variantBID: DeckVariant.ID?

    var body: some View {
        if model.selectableVariants.count >= 2 {
            Section {
                variantPicker(
                    title: L10n.Decks.Competition.compareA,
                    selection: $variantAID,
                    fallback: model.selectedVariant?.id
                )
                variantPicker(
                    title: L10n.Decks.Competition.compareB,
                    selection: $variantBID,
                    fallback: defaultVariantBID
                )
                if let comparison {
                    comparisonContent(comparison)
                }
            } header: {
                Text(L10n.Decks.Competition.compareTitle)
            } footer: {
                Text(L10n.Decks.Competition.compareDisclaimer)
            }
        }
    }

    private var effectiveVariantAID: DeckVariant.ID? {
        variantAID ?? model.selectedVariant?.id ?? model.selectableVariants.first?.id
    }

    private var defaultVariantBID: DeckVariant.ID? {
        model.selectableVariants.first { $0.id != effectiveVariantAID }?.id
    }

    private var effectiveVariantBID: DeckVariant.ID? {
        if let variantBID, variantBID != effectiveVariantAID {
            return variantBID
        }
        return defaultVariantBID
    }

    private var comparison: VariantComparison? {
        model.comparison(variantAID: effectiveVariantAID, variantBID: effectiveVariantBID)
    }

    private func variantPicker(
        title: String,
        selection: Binding<DeckVariant.ID?>,
        fallback: DeckVariant.ID?
    ) -> some View {
        Picker(
            title,
            selection: Binding(
                get: { selection.wrappedValue ?? fallback },
                set: { selection.wrappedValue = $0 }
            )
        ) {
            ForEach(model.selectableVariants) { variant in
                Text(variant.name).tag(Optional(variant.id))
            }
        }
        .accessibilityIdentifier("competition.comparePicker")
    }

    @ViewBuilder
    private func comparisonContent(_ comparison: VariantComparison) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: PTLSpacing.lg) {
                variantColumn(
                    name: comparison.variantA.name,
                    statistics: comparison.statisticsA,
                    firstSecond: comparison.firstSecondA
                )
                variantColumn(
                    name: comparison.variantB.name,
                    statistics: comparison.statisticsB,
                    firstSecond: comparison.firstSecondB
                )
            }
            VStack(alignment: .leading, spacing: PTLSpacing.md) {
                variantColumn(
                    name: comparison.variantA.name,
                    statistics: comparison.statisticsA,
                    firstSecond: comparison.firstSecondA
                )
                variantColumn(
                    name: comparison.variantB.name,
                    statistics: comparison.statisticsB,
                    firstSecond: comparison.firstSecondB
                )
            }
        }
        .accessibilityIdentifier("competition.comparison")
        Text(L10n.Decks.Competition.compareDelta(deltaText(comparison.winRateDelta)))
            .font(.caption)
            .foregroundStyle(appTheme.palette.textSecondary)
        if let overlap = comparison.intervalsOverlap {
            Label(
                overlap
                    ? L10n.Decks.Competition.compareOverlap
                    : L10n.Decks.Competition.compareNoOverlap,
                systemImage: overlap ? "arrow.left.and.right" : "arrow.up.right"
            )
            .font(.caption)
            .foregroundStyle(appTheme.palette.textSecondary)
        }
        if comparison.hasSmallSample {
            Label(L10n.Decks.Competition.smallSample, systemImage: "exclamationmark.triangle")
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
        }
        diffContent(comparison)
    }

    private func variantColumn(
        name: String,
        statistics: MatchStatistics,
        firstSecond: FirstSecondStatistics
    ) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            DeckMatchStatisticsRow(name: name, statistics: statistics)
            if firstSecond.goingFirst.totalMatches > 0 {
                DeckMatchStatisticsRow(
                    name: L10n.Decks.Competition.goingFirst,
                    statistics: firstSecond.goingFirst
                )
            }
            if firstSecond.goingSecond.totalMatches > 0 {
                DeckMatchStatisticsRow(
                    name: L10n.Decks.Competition.goingSecond,
                    statistics: firstSecond.goingSecond
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func diffContent(_ comparison: VariantComparison) -> some View {
        Text(L10n.Decks.Competition.compareDiffTitle)
            .font(.subheadline.weight(.semibold))
        if comparison.diffLines.isEmpty {
            Text(L10n.Decks.Competition.compareNoDiff)
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
        } else {
            ForEach(comparison.diffLines, id: \.deckLimitID) { line in
                LabeledContent {
                    Text(verbatim: "\(line.quantityInA) → \(line.quantityInB)")
                        .monospacedDigit()
                } label: {
                    Text(verbatim: line.deckLimitID)
                        .font(.caption)
                }
            }
        }
    }

    private func deltaText(_ delta: Double) -> String {
        let formatted = delta.formatted(.percent.precision(.fractionLength(0...1)))
        return delta > 0 ? "+\(formatted)" : formatted
    }
}
