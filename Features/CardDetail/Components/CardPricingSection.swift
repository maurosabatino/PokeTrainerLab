import Charts
import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// One compact two-column table; only actual reported metrics get rows.
struct CardPriceMetricTable: View {
    @Environment(\.appTheme) private var appTheme
    let entry: CardPriceEntry

    var body: some View {
        VStack(spacing: PTLSpacing.xs) {
            ForEach(metrics, id: \.title) { metric in
                CardMarketMetricRow(title: metric.title, amount: metric.amount, currency: entry.currencyCode)
            }
            if let date = entry.updatedAt.flatMap(CardMarketSummary.parseISODate) {
                Text(String(format: String(localized: "card_detail.market.updated"),
                            date.formatted(date: .abbreviated, time: .omitted)))
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("cardDetail.market.metrics.\(entry.market.rawValue)")
    }

    private struct Metric { let title: String; let amount: Double }

    private var metrics: [Metric] {
        let market = entry.market
        let pairs = [
            (L10n.CardDetail.marketPrice, CardMarketPrintingProjection.positive(entry.marketPrice) ?? entry.trend),
            (L10n.CardDetail.lowPrice, entry.low),
            (L10n.CardDetail.averagePrice, CardMarketPrintingProjection.positive(entry.average) ?? entry.mid),
            (String(localized: "card_detail.market.high"), entry.high),
            (String(localized: "card_detail.market.direct_low"), entry.directLow),
            (String(localized: "card_detail.market.average1"), market == .cardmarket ? entry.average1 : nil),
            (L10n.CardDetail.average7, market == .cardmarket ? entry.average7 : nil),
            (L10n.CardDetail.average30, market == .cardmarket ? entry.average30 : nil)
        ]
        return pairs.compactMap { title, value in
            CardMarketPrintingProjection.positive(value).map { Metric(title: title, amount: $0) }
        }
    }
}

struct CardMarketMetricRow: View {
    @Environment(\.appTheme) private var appTheme
    let title: String
    let amount: Double
    let currency: String

    var body: some View {
        LabeledContent {
            Text(amount, format: .currency(code: currency))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(appTheme.palette.textPrimary)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        } label: {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(appTheme.palette.textSecondary)
        }
    }
}

/// One observed series at a time: never compare prices in different
/// currencies, conditions, printing finishes or provider scopes.
struct CardMarketHistorySection: View {
    @Environment(\.appTheme) private var appTheme
    let snapshots: [PriceSnapshot]
    let variants: [PokemonCard]
    let selectedCard: PokemonCard?
    @State private var range: DeepCollectionUseCase.PriceHistoryRange = .days90
    @State private var selectedSeriesID: String?

    private var series: [DeepCollectionUseCase.PriceSeriesStats] {
        DeepCollectionUseCase().priceSeries(snapshots: snapshots)
    }

    var body: some View {
        let options = series
        let selected = options.first { $0.id == selectedSeriesID }
            ?? options.first { $0.variantID == selectedCard?.identity.variantID && $0.source == .tcgdexCardmarket }
            ?? options.first { $0.variantID == selectedCard?.identity.variantID }
            ?? options.first
        PTLCardContainer {
            VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                ViewThatFits(in: .horizontal) {
                    HStack { heading; Spacer(minLength: PTLSpacing.xs); sourcePicker(selected, options: options) }
                    VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                        heading
                        sourcePicker(selected, options: options)
                    }
                }
                if let selected {
                    PTLChipFlow {
                        ForEach(DeepCollectionUseCase.PriceHistoryRange.allCases, id: \.self) { period in
                            PTLChip(title: periodLabel(period), isSelected: range == period) { range = period }
                        }
                    }
                    if let filtered = DeepCollectionUseCase().priceSeries(
                        snapshots: selected.points, range: range
                    ).first, let last = filtered.last {
                        historyContent(filtered, last: last)
                    } else {
                        Text(String(localized: "card_detail.market.period_empty"))
                            .font(.subheadline)
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                } else {
                    Text(L10n.Deep.Prices.empty)
                        .font(.subheadline)
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
            }
        }
        .accessibilityIdentifier("cardDetail.market.history")
    }

    private var heading: some View {
        Label(L10n.Deep.Prices.history, systemImage: "chart.line.uptrend.xyaxis")
            .font(.headline)
            .foregroundStyle(appTheme.palette.textPrimary)
    }

    @ViewBuilder
    private func sourcePicker(
        _ selected: DeepCollectionUseCase.PriceSeriesStats?,
        options: [DeepCollectionUseCase.PriceSeriesStats]
    ) -> some View {
        if let selected {
            Menu {
                Picker(L10n.Deep.Prices.title, selection: Binding(
                    get: { selected.id }, set: { selectedSeriesID = $0 }
                )) {
                    ForEach(options) { option in
                        Text(seriesTitle(option)).tag(option.id)
                    }
                }
            } label: {
                HStack(spacing: PTLSpacing.xxs) {
                    Text(seriesTitle(selected))
                    Image(systemName: "chevron.down")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(appTheme.palette.accentText)
                .fixedSize(horizontal: true, vertical: false)
            }
            .accessibilityIdentifier("cardDetail.market.history.source")
        }
    }

    private func seriesTitle(_ option: DeepCollectionUseCase.PriceSeriesStats) -> String {
        let source: CardMarketSource = switch option.source {
        case .tcgdexCardmarket: .cardmarket
        case .tcgdexTCGplayer: .tcgPlayer
        case .cardTraderZero: .cardTraderZero
        }
        var parts = [source.title, option.currencyCode]
        if variants.count > 1, let variant = variants.first(where: { $0.identity.variantID == option.variantID }) {
            parts.append(CardMarketHeroFinish.label(variant, among: variants))
        }
        if option.source == .cardTraderZero {
            if let language = option.languageCode { parts.append(language.uppercased()) }
            parts.append(option.condition ?? L10n.CardTrader.conditionLabel(.any))
        }
        return parts.joined(separator: " · ")
    }

    private func periodLabel(_ period: DeepCollectionUseCase.PriceHistoryRange) -> String {
        if period == .all { return L10n.Deep.Prices.rangeAll }
        return String(format: String(localized: "card_detail.market.period_days"), period.rawValue)
    }

    @ViewBuilder
    private func historyContent(
        _ data: DeepCollectionUseCase.PriceSeriesStats, last: PriceSnapshot
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: PTLSpacing.xs) {
            Text(last.amount, format: .currency(code: last.currencyCode))
                .font(.title2.weight(.bold).monospacedDigit())
            Spacer()
            Text(data.points.count == 1
                 ? String(localized: "card_detail.market.observation_one")
                 : String(format: String(localized: "card_detail.market.observation_count"), data.points.count))
                .font(.caption.weight(.semibold))
                .foregroundStyle(appTheme.palette.textSecondary)
        }
        Text(last.capturedAt.formatted(date: .abbreviated, time: .shortened))
            .font(.caption)
            .foregroundStyle(appTheme.palette.textSecondary)
        if data.points.count >= 2 {
            observedChart(data)
            if let minimum = data.minimum, let maximum = data.maximum, let change = data.change {
                Text(L10n.Deep.Prices.stats(
                    min: minimum.formatted(.currency(code: data.currencyCode)),
                    max: maximum.formatted(.currency(code: data.currencyCode)),
                    change: change.formatted(.currency(code: data.currencyCode))
                ))
                .font(.caption.monospacedDigit())
                .foregroundStyle(appTheme.palette.textSecondary)
            }
        } else {
            Text(String(localized: "card_detail.market.chart_pending"))
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
        }
        if data.source == .cardTraderZero {
            Text(L10n.Deep.Prices.cardTraderCacheNote)
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
        }
    }

    private func observedChart(_ data: DeepCollectionUseCase.PriceSeriesStats) -> some View {
        // Only observed dates and prices are plotted. Line segments connect
        // consecutive observation days; missing days are not interpolated.
        let segments = chartSegments(data.points)
        return Chart {
            ForEach(Array(segments.enumerated()), id: \.offset) { index, points in
                ForEach(points) { point in
                    if points.count > 1 {
                        LineMark(x: .value("Date", point.capturedAt),
                                 y: .value("Price", point.amount),
                                 series: .value("Segment", index))
                            .foregroundStyle(appTheme.palette.accent)
                    }
                    PointMark(x: .value("Date", point.capturedAt), y: .value("Price", point.amount))
                        .foregroundStyle(appTheme.palette.accent)
                }
            }
        }
        .chartLegend(.hidden)
        .chartYAxis {
            AxisMarks(position: .leading) { _ in
                AxisGridLine()
                AxisValueLabel(format: .currency(code: data.currencyCode))
            }
        }
        .frame(height: 140)
        .accessibilityLabel(L10n.CardDetail.historyChartLabel)
        .accessibilityIdentifier("cardDetail.market.history.chart")
    }

    private func chartSegments(_ points: [PriceSnapshot]) -> [[PriceSnapshot]] {
        var segments: [[PriceSnapshot]] = []
        for point in points {
            if let previous = segments.last?.last,
               Int(point.capturedAt.timeIntervalSince1970 / 86_400)
                    - Int(previous.capturedAt.timeIntervalSince1970 / 86_400) <= 1 {
                segments[segments.count - 1].append(point)
            } else {
                segments.append([point])
            }
        }
        return segments
    }
}
