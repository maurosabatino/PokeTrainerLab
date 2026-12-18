import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

struct CardPricingSection: View {
    let pricing: CardPricing?
    let isLoading: Bool
    let errorMessage: String?
    let onRefresh: () async -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.md) {
            HStack {
                Label(L10n.CardDetail.pricesTitle, systemImage: "tag")
                    .font(.headline)
                Spacer()
                if isLoading {
                    ProgressView()
                } else {
                    Button {
                        Task { await onRefresh() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel(L10n.CardDetail.refreshPrices)
                }
            }
            Text(L10n.CardDetail.pricingScope)
                .font(.footnote)
                .foregroundStyle(PTLColors.secondaryText)

            if let pricing, !pricing.entries.isEmpty {
                ForEach(CardPriceMarket.allCases, id: \.self) { market in
                    let entries = pricing.entries.filter { $0.market == market }
                    if !entries.isEmpty {
                        marketCard(market, entries: entries)
                    }
                }
            } else if !isLoading, errorMessage == nil {
                PTLStateView(
                    PTLStateContent(kind: .empty, title: L10n.CardDetail.noPrices, systemImage: "tag.slash")
                )
            }
            if let errorMessage {
                Label(errorMessage, systemImage: "wifi.exclamationmark")
                    .font(.footnote)
                    .foregroundStyle(PTLColors.secondaryText)
            }
        }
    }

    private func marketCard(_ market: CardPriceMarket, entries: [CardPriceEntry]) -> some View {
        PTLCardContainer {
            VStack(alignment: .leading, spacing: PTLSpacing.md) {
                Text(verbatim: market == .cardmarket ? "Cardmarket · EUR" : "TCGplayer · USD")
                    .font(.headline)
                ForEach(Array(entries.enumerated()), id: \.offset) { index, entry in
                    if index > 0 {
                        Divider()
                    }
                    VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                        Text(verbatim: entry.variant ?? "Standard")
                            .font(.subheadline.weight(.medium))
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .top, spacing: PTLSpacing.lg) { metrics(entry) }
                            VStack(alignment: .leading, spacing: PTLSpacing.sm) { metrics(entry) }
                        }
                        if let updated = entry.updatedAt,
                           let date = ISO8601DateFormatter().date(from: updated)
                           ?? ISO8601DateFormatter.fractional.date(from: updated) {
                            Text(date, format: .dateTime.day().month().year())
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(PTLColors.secondaryText)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func metrics(_ entry: CardPriceEntry) -> some View {
        metric(L10n.CardDetail.marketPrice, value: entry.marketPrice ?? entry.trend, currency: entry.currencyCode)
        metric(L10n.CardDetail.lowPrice, value: entry.low, currency: entry.currencyCode)
        metric(L10n.CardDetail.averagePrice, value: entry.average ?? entry.mid, currency: entry.currencyCode)
        if entry.market == .cardmarket {
            metric(L10n.CardDetail.average7, value: entry.average7, currency: entry.currencyCode)
            metric(L10n.CardDetail.average30, value: entry.average30, currency: entry.currencyCode)
        }
    }

    private func metric(_ title: String, value: Double?, currency: String) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
            Text(title)
                .font(.caption)
                .foregroundStyle(PTLColors.secondaryText)
            if let value, value.isFinite, value >= 0 {
                Text(value, format: .currency(code: currency))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            } else {
                Text("—")
                    .foregroundStyle(PTLColors.secondaryText)
            }
        }
    }
}

#Preview {
    CardPricingSection(
        pricing: nil, isLoading: false, errorMessage: nil, onRefresh: {}
    )
    .padding()
}

private extension ISO8601DateFormatter {
    static var fractional: ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }
}
