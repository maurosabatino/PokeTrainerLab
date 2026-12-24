import Charts
import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// Collection progress from the catalog aggregates `HomeViewModel`
/// already loads: owned printings over the downloaded catalog, plus
/// the best-covered series. An empty catalog is declared, not
/// rendered as 0% progress.
struct HomeCollectionProgressSectionView: View {
    @Environment(\.appTheme) private var theme

    let ownedCount: Int
    let totalCount: Int
    let progress: Double
    let seriesProgresses: [SeriesProgress]
    let showsOwnedCount: Bool
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            HomeDashboardSectionHeader(title: L10n.Appearance.collection)
            if totalCount == 0 {
                HomeDashboardEmptyState(
                    title: L10n.Home.Dashboard.collectionEmpty,
                    message: nil,
                    systemImage: "rectangle.stack"
                )
            } else {
                progressCard
            }
        }
    }

    private var progressCard: some View {
        Button(action: action) {
            PTLCardContainer {
                VStack(alignment: .leading, spacing: PTLSpacing.md) {
                    HStack(alignment: .firstTextBaseline, spacing: PTLSpacing.md) {
                        if showsOwnedCount {
                            VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                                Text(ownedCount, format: .number)
                                    .font(PTLTypography.metric)
                                    .monospacedDigit()
                                Text(L10n.Appearance.ownedPrintings)
                                    .font(.caption)
                                    .foregroundStyle(theme.palette.textSecondary)
                            }
                            Spacer(minLength: 0)
                        }
                        VStack(alignment: showsOwnedCount ? .trailing : .leading, spacing: PTLSpacing.xxs) {
                            Text(
                                progress,
                                format: .percent.precision(.fractionLength(0))
                            )
                            .font(PTLTypography.metricSmall)
                            .foregroundStyle(theme.palette.accentText)
                            Text(L10n.Appearance.loadedCatalog)
                                .font(.caption)
                                .foregroundStyle(theme.palette.textSecondary)
                        }
                    }
                    ProgressView(value: progress)
                        .tint(theme.palette.accent)
                    ForEach(seriesProgresses.prefix(3)) { series in
                        seriesRow(series)
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(L10n.Appearance.explore)
        .accessibilityIdentifier("home.collection.progress")
    }

    private var accessibilityLabel: String {
        L10n.Home.Dashboard.collectionAccessibility(
            owned: ownedCount,
            total: totalCount,
            percent: progress.formatted(.percent.precision(.fractionLength(0)))
        )
    }

    private func seriesRow(_ series: SeriesProgress) -> some View {
        HStack(spacing: PTLSpacing.sm) {
            Text(series.name)
                .font(.caption.weight(.semibold))
                .frame(minWidth: 64, alignment: .leading)
            ProgressView(value: series.progress)
                .tint(theme.palette.accent)
            Text(verbatim: "\(series.ownedCards) / \(series.totalCards)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(theme.palette.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Latest recorded matches with a Swift Charts cumulative score-rate
/// trend over at most the last ten. No matches means an honest empty
/// state; an unreadable match store is declared unavailable.
struct HomeRecentMatchesSectionView: View {
    @Environment(\.appTheme) private var theme

    let recentMatches: [MatchRecord]
    let trendPoints: [HomeMatchTrendPoint]
    let statistics: MatchStatistics
    let isUnavailable: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            HomeDashboardSectionHeader(title: L10n.Home.Dashboard.matchesTitle)
            if recentMatches.isEmpty {
                emptyState
            } else {
                PTLCardContainer {
                    VStack(alignment: .leading, spacing: PTLSpacing.md) {
                        summaryLine
                        trendChart
                        Divider()
                        ForEach(recentMatches) { match in
                            matchRow(match)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if isUnavailable {
            HomeDashboardEmptyState(
                title: L10n.Home.Dashboard.sectionUnavailable,
                message: nil,
                systemImage: "chart.xyaxis.line"
            )
        } else {
            HomeDashboardEmptyState(
                title: L10n.Home.noRecordedMatches,
                message: L10n.Decks.Competition.emptyMatches,
                systemImage: "chart.xyaxis.line"
            )
        }
    }

    private var summaryLine: some View {
        HStack(spacing: PTLSpacing.sm) {
            Text(L10n.Home.Dashboard.matchesRecentCount(trendPoints.count))
                .font(PTLTypography.subheadlineSemibold)
            Spacer()
            Text(L10n.Decks.Competition.record(statistics))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(theme.palette.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var trendChart: some View {
        Chart {
            ForEach(trendPoints) { point in
                AreaMark(
                    x: .value(L10n.Home.Dashboard.matchesAxisMatch, point.index),
                    y: .value(L10n.Home.Dashboard.matchesScoreRate, point.scoreRate)
                )
                .foregroundStyle(theme.palette.accent.opacity(0.14))
                .interpolationMethod(.catmullRom)
                LineMark(
                    x: .value(L10n.Home.Dashboard.matchesAxisMatch, point.index),
                    y: .value(L10n.Home.Dashboard.matchesScoreRate, point.scoreRate)
                )
                .foregroundStyle(theme.palette.accent)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .interpolationMethod(.catmullRom)
                PointMark(
                    x: .value(L10n.Home.Dashboard.matchesAxisMatch, point.index),
                    y: .value(L10n.Home.Dashboard.matchesScoreRate, point.scoreRate)
                )
                .foregroundStyle(theme.palette.accent)
                .symbolSize(56)
            }
        }
        .chartYScale(domain: 0 ... 1)
        .chartYAxis {
            AxisMarks(values: [0.0, 0.5, 1.0]) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let rate = value.as(Double.self) {
                        Text(rate, format: .percent)
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: trendPoints.map(\.index)) { _ in
                AxisValueLabel()
            }
        }
        .frame(minHeight: 160)
        .accessibilityLabel(chartAccessibilityLabel)
        .accessibilityIdentifier("home.matches.chart")
    }

    private var chartAccessibilityLabel: String {
        let rate = statistics.winRate
            .formatted(.percent.precision(.fractionLength(0)))
        return L10n.Home.Dashboard.matchesChartAccessibility(
            record: L10n.Decks.Competition.record(statistics),
            rate: rate
        )
    }

    private func matchRow(_ match: MatchRecord) -> some View {
        HStack(spacing: PTLSpacing.sm) {
            outcomeBadge(match.outcome)
            Text(opponentName(match))
                .font(.subheadline)
                .lineLimit(1)
            Spacer(minLength: 0)
            Text(match.playedAt, format: .dateTime.day().month())
                .font(.caption.monospacedDigit())
                .foregroundStyle(theme.palette.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func opponentName(_ match: MatchRecord) -> String {
        let name = match.opponentArchetype.name
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? L10n.Home.Dashboard.matchesUnknownOpponent : name
    }

    @ViewBuilder
    private func outcomeBadge(_ outcome: MatchOutcome) -> some View {
        switch outcome {
        case .win:
            PTLBadge(
                L10n.Decks.Competition.outcome(outcome),
                foreground: theme.palette.successText,
                background: theme.palette.successSoft
            )
        case .loss:
            PTLBadge(
                L10n.Decks.Competition.outcome(outcome),
                foreground: theme.palette.danger,
                background: theme.palette.dangerSoft
            )
        case .tie:
            PTLBadge(
                L10n.Decks.Competition.outcome(outcome),
                foreground: theme.palette.warning,
                background: theme.palette.warningSoft
            )
        }
    }
}
