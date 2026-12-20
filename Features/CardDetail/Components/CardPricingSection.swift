import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

struct CardPricingSection: View {
    @Environment(\.appTheme) private var appTheme
    let pricing: CardPricing?
    let isLoading: Bool
    let errorMessage: String?
    /// Marketplace visibility for the card's catalog: a disabled
    /// Cardmarket hides its per-market detail here too (TCGplayer
    /// is not a selectable marketplace and always shows).
    var selection: MarketplaceCatalogSelection = MarketplaceCatalogSelection()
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
                .foregroundStyle(appTheme.palette.textSecondary)

            // The market hero above owns the honest empty state;
            // here only real per-market detail is listed.
            if let pricing, !pricing.entries.isEmpty {
                ForEach(CardPriceMarket.allCases, id: \.self) { market in
                    let entries = pricing.entries.filter { $0.market == market }
                    if !entries.isEmpty,
                       market != .cardmarket || selection.isCardmarketEnabled {
                        marketCard(market, entries: entries)
                    }
                }
            }
            if let errorMessage {
                Label(errorMessage, systemImage: "wifi.exclamationmark")
                    .font(.footnote)
                    .foregroundStyle(appTheme.palette.textSecondary)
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
                                .foregroundStyle(appTheme.palette.textSecondary)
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
                .foregroundStyle(appTheme.palette.textSecondary)
            // A zero amount is "no price", never a real €0,00.
            if let value, value.isFinite, value > 0 {
                Text(value, format: .currency(code: currency))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            } else {
                Text("—")
                    .foregroundStyle(appTheme.palette.textSecondary)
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
