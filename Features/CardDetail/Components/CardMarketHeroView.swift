import Charts
import Foundation
import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// One price source shown in the market hero. Brands stay verbatim;
/// every amount travels with its own currency and is never converted.
enum CardMarketSource: String, Hashable, CaseIterable {
    case cardTraderZero
    case cardmarket
    case tcgPlayer

    var title: String {
        switch self {
        case .cardTraderZero: "CardTrader Zero"
        case .cardmarket: "Cardmarket"
        case .tcgPlayer: "TCGplayer"
        }
    }

    var systemImage: String {
        switch self {
        case .cardTraderZero: "storefront"
        case .cardmarket: "tag"
        case .tcgPlayer: "dollarsign.circle"
        }
    }

    var snapshotSource: PriceSnapshotSource {
        switch self {
        case .cardTraderZero: .cardTraderZero
        case .cardmarket: .tcgdexCardmarket
        case .tcgPlayer: .tcgdexTCGplayer
        }
    }
}

/// The cheapest real offer one source currently declares for this
/// card. Amounts are always finite and strictly positive: a zero or
/// missing price is "no price", never a €0,00 offer.
struct CardMarketOffer: Hashable, Identifiable {
    let source: CardMarketSource
    let amount: Double
    let currencyCode: String
    /// Printing variant the amount refers to (e.g. "holo"), when the
    /// source distinguishes variants.
    let variantLabel: String?
    /// When the source data was fetched/updated, when declared.
    let updatedAt: Date?

    var id: String { "\(source.rawValue)|\(variantLabel ?? "")|\(currencyCode)" }
}

/// Best-price summary across the sources the app already queries:
/// CardTrader Zero (BYOK) and the cached TCGdex pricing
/// (Cardmarket/TCGplayer). No new network, no invented rates: the
/// hero is the cheapest EUR offer; only when no EUR price exists
/// does it fall back to another currency, labelled as such.
struct CardMarketSummary: Hashable {
    /// One cheapest offer per source, in source order.
    let offers: [CardMarketOffer]

    var best: CardMarketOffer? {
        let eurOffers = offers.filter { $0.currencyCode.uppercased() == "EUR" }
        return (eurOffers.isEmpty ? offers : eurOffers)
            .min { $0.amount < $1.amount }
    }

    func offer(for source: CardMarketSource) -> CardMarketOffer? {
        offers.first { $0.source == source }
    }

    /// Delta against the hero, only within the same currency.
    func delta(of offer: CardMarketOffer) -> Double? {
        guard let best, offer.id != best.id,
              offer.currencyCode.uppercased() == best.currencyCode.uppercased()
        else { return nil }
        return offer.amount - best.amount
    }

    static func usableAmount(_ value: Double?) -> Double? {
        guard let value, value.isFinite, value > 0 else { return nil }
        return value
    }

    static func make(
        pricing: CardPricing?,
        cardTraderOutcome: CardTraderQuoteOutcome?,
        selection: MarketplaceCatalogSelection = MarketplaceCatalogSelection()
    ) -> CardMarketSummary {
        var offers: [CardMarketOffer] = []
        // A marketplace the user disabled in Settings contributes no
        // offer at all: hero, chips and comparison all read this
        // summary, so filtering here hides it everywhere at once.
        // CardTrader is appended first (primary), so it also wins an
        // exact-price tie in `best`.
        if selection.isCardTraderEnabled,
           case let .quote(quote) = cardTraderOutcome,
           let minimum = usableAmount(quote.minimumZeroPriceEUR) {
            offers.append(CardMarketOffer(
                source: .cardTraderZero, amount: minimum,
                currencyCode: "EUR", variantLabel: nil,
                updatedAt: quote.fetchedAt
            ))
        }
        if let pricing {
            if selection.isCardmarketEnabled,
               let offer = bestOffer(in: pricing, market: .cardmarket, source: .cardmarket) {
                offers.append(offer)
            }
            if let offer = bestOffer(in: pricing, market: .tcgPlayer, source: .tcgPlayer) {
                offers.append(offer)
            }
        }
        return CardMarketSummary(offers: offers)
    }

    /// The compact "from" label is a minimum listing, not a trend or
    /// average. Unverified finish aliases and stale source dates do not
    /// qualify; the full market sheet still exposes its broader base-card
    /// statistics, timestamps and cache guidance.
    static func minimumListing(
        for variantID: String,
        language: CardLanguage,
        pricing: CardPricing?,
        cardTraderOutcome: CardTraderQuoteOutcome?,
        selection: MarketplaceCatalogSelection,
        now: Date = .now
    ) -> CardMarketOffer? {
        var offers: [CardMarketOffer] = []
        func isRecent(_ date: Date, within maxAge: TimeInterval) -> Bool {
            let age = now.timeIntervalSince(date)
            return age >= 0 && age <= maxAge
        }
        // CardTrader's resolver already matches the selected exact printing.
        // Honor its existing six-hour device cache window (the sheet explains
        // that upstream itself may cache the data for up to another day).
        if selection.isCardTraderEnabled,
           case let .quote(quote) = cardTraderOutcome,
           isRecent(quote.fetchedAt, within: CardTraderQuote.deviceCacheTTL),
           let amount = usableAmount(quote.minimumZeroPriceEUR) {
            offers.append(.init(source: .cardTraderZero, amount: amount, currencyCode: "EUR",
                                variantLabel: nil, updatedAt: quote.fetchedAt))
        }
        // TCGdex prices identify a base catalog record, not every parallel
        // finish. Never transfer its low price to a different variant ID.
        if let pricing, pricing.variantID == variantID, pricing.language == language {
            let usEntries = pricing.entries.filter { $0.market == .tcgPlayer }
            for entry in pricing.entries {
                let source: CardMarketSource
                switch entry.market {
                case .cardmarket:
                    guard selection.isCardmarketEnabled, entry.variant == nil else { continue }
                    source = .cardmarket
                case .tcgPlayer:
                    guard usEntries.count == 1,
                          ["normal", "holofoil", "holo", ""].contains(entry.variant?.lowercased() ?? "") else { continue }
                    source = .tcgPlayer
                }
                guard let amount = usableAmount(entry.low),
                      let date = entry.updatedAt.flatMap(parseISODate),
                      isRecent(date, within: 48 * 60 * 60) else { continue }
                offers.append(.init(source: source, amount: amount, currencyCode: entry.currencyCode,
                                    variantLabel: entry.variant, updatedAt: date))
            }
        }
        return CardMarketSummary(offers: offers).best
    }

    private static func bestOffer(
        in pricing: CardPricing, market: CardPriceMarket, source: CardMarketSource
    ) -> CardMarketOffer? {
        pricing.entries
            .filter { $0.market == market }
            .compactMap { entry -> CardMarketOffer? in
                // Cheapest declared figure first: the low listing when
                // present, otherwise the source's reference price.
                let amount = usableAmount(entry.low)
                    ?? usableAmount(market == .cardmarket ? entry.trend : entry.marketPrice)
                    ?? usableAmount(entry.average ?? entry.mid)
                guard let amount else { return nil }
                return CardMarketOffer(
                    source: source, amount: amount,
                    currencyCode: entry.currencyCode,
                    variantLabel: entry.variant,
                    updatedAt: entry.updatedAt.flatMap(parseISODate)
                )
            }
            .min { $0.amount < $1.amount }
    }

    static func parseISODate(_ value: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: value) { return date }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: value)
    }
}

/// "Mercato" hero for the card-detail Prezzi section (Slice E,
/// option A): best real price up top, one chip per source
/// (CardTrader Zero / Cardmarket cache / TCGplayer), a sparkline
/// only from real recorded snapshots of the winning source, the
/// source comparison underneath, and the watch threshold integrated
/// at the bottom. Absent prices render as an honest empty state,
/// never as 0,00. A marketplace disabled in Settings
/// (`marketplacePreferences`) is hidden from hero, chips, comparison
/// and browser links, and the threshold hides when both are off.
struct CardMarketHeroView<WatchContent: View>: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.priceWatchRepository) private var priceWatchRepository

    let pricing: CardPricing?
    let cardTraderOutcome: CardTraderQuoteOutcome?
    let isLoadingPricing: Bool
    let isLoadingCardTrader: Bool
    /// Real recorded snapshots for this card (all sources); the
    /// sparkline picks the winning source's homogeneous series.
    let history: [PriceSnapshot]
    var card: PokemonCard?
    var cardTraderMapping: CardTraderMapping?
    var marketplacePreferences: MarketplacePreferences = .default
    /// Catalog the card belongs to; marketplace visibility is
    /// selected per catalog in Settings.
    var catalog: MarketplaceCatalog = .international
    @ViewBuilder let watchContent: () -> WatchContent

    @State private var presentedLink: MarketplaceLinkItem?

    private var selection: MarketplaceCatalogSelection {
        marketplacePreferences.selection(for: catalog)
    }

    private var summary: CardMarketSummary {
        CardMarketSummary.make(
            pricing: pricing, cardTraderOutcome: cardTraderOutcome,
            selection: selection
        )
    }

    /// Skeleton only while nothing real is on screen yet; a refresh
    /// keeps the loaded hero visible (shimmer rule).
    private var isInitialLoading: Bool {
        (isLoadingPricing
            || (selection.isCardTraderEnabled && isLoadingCardTrader))
            && summary.offers.isEmpty
            && pricing == nil
            && cardTraderOutcome == nil
    }

    var body: some View {
        PTLCardContainer {
            VStack(alignment: .leading, spacing: PTLSpacing.md) {
                if isInitialLoading {
                    heroSkeleton
                } else {
                    heroContent
                }
                // The threshold watches marketplace prices: with both
                // marketplaces disabled there is nothing to watch, so
                // it hides. With one still enabled it stays; making
                // watchlist evaluation respect a single disabled
                // source is gated in the watchlist evaluation.
                if priceWatchRepository != nil,
                   selection.hasAnyEnabled {
                    Divider()
                    VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                        Label(L10n.CardDetail.watchThresholdTitle, systemImage: "bell")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(appTheme.palette.textPrimary)
                        watchContent()
                    }
                }
            }
        }
        .accessibilityIdentifier("cardDetail.marketHero")
    }

    // MARK: - Hero

    @ViewBuilder
    private var heroContent: some View {
        if let best = summary.best {
            VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                Text(L10n.CardDetail.bestPrice)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(appTheme.palette.textSecondary)
                    .textCase(.uppercase)
                HStack(alignment: .firstTextBaseline, spacing: PTLSpacing.sm) {
                    Text(best.amount, format: .currency(code: best.currencyCode))
                        .font(PTLTypography.metric)
                        .monospacedDigit()
                        .foregroundStyle(appTheme.palette.textPrimary)
                    bestBadge
                }
                Text(verbatim: bestCaption(best))
                    .font(.footnote)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(Text(verbatim: bestAccessibilityLabel(best)))
        } else {
            VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                Text(L10n.CardDetail.bestPrice)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(appTheme.palette.textSecondary)
                    .textCase(.uppercase)
                Text(verbatim: "—")
                    .font(PTLTypography.metric)
                    .foregroundStyle(appTheme.palette.textSecondary)
                Text(selection.hasAnyEnabled
                    ? L10n.CardDetail.noPriceHint
                    : L10n.CardDetail.marketplacesDisabledHint)
                    .font(.footnote)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
        }
        sourceChips
        marketplaceLinks
        if let best = summary.best {
            sparklineSection(for: best)
            comparisonRows(best: best)
        }
    }

    private var bestBadge: some View {
        Text(L10n.CardDetail.bestBadge)
            .font(.caption.weight(.bold))
            .foregroundStyle(appTheme.palette.accentText)
            .padding(.horizontal, PTLSpacing.xs)
            .padding(.vertical, PTLSpacing.xxs)
            .background(appTheme.palette.accentSoft, in: Capsule())
    }

    private func bestCaption(_ best: CardMarketOffer) -> String {
        var parts = [best.source.title]
        if let variant = best.variantLabel, !variant.isEmpty {
            parts.append(variant)
        }
        if best.source == .cardmarket {
            parts.append(cacheCaption(best.updatedAt))
        } else if let updatedAt = best.updatedAt {
            parts.append(updatedAt.formatted(date: .abbreviated, time: .shortened))
        }
        return parts.joined(separator: " · ")
    }

    private func bestAccessibilityLabel(_ best: CardMarketOffer) -> String {
        "\(L10n.CardDetail.bestPrice): "
            + "\(best.amount.formatted(.currency(code: best.currencyCode))) "
            + "(\(bestCaption(best)))"
    }

    private func cacheCaption(_ date: Date?) -> String {
        guard let date else { return L10n.CardDetail.cacheLabel }
        return L10n.CardDetail.cacheAt(
            date.formatted(date: .abbreviated, time: .omitted)
        )
    }

    // MARK: - Source chips

    private var sourceChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: PTLSpacing.xs) {
                ForEach(CardMarketSource.allCases, id: \.self) { source in
                    if showsChip(for: source) {
                        sourceChip(source)
                    }
                }
            }
        }
        .accessibilityIdentifier("cardDetail.marketHero.chips")
    }

    private func showsChip(for source: CardMarketSource) -> Bool {
        switch source {
        case .cardTraderZero:
            // Hidden when the marketplace is disabled in Settings.
            // Otherwise shown whenever the lookup ran (or is
            // running): its state — price, inactive, no offers — is
            // part of the honest picture. Absent only when never
            // queried.
            return selection.isCardTraderEnabled
                && (cardTraderOutcome != nil || isLoadingCardTrader)
        case .cardmarket:
            return selection.isCardmarketEnabled
                && (summary.offer(for: source) != nil
                    || (pricing?.entries.contains { $0.market == .cardmarket }
                        ?? false))
        case .tcgPlayer:
            return summary.offer(for: source) != nil
                || (pricing?.entries.contains { $0.market == .tcgPlayer }
                    ?? false)
        }
    }

    // MARK: - Marketplace browser links

    @ViewBuilder
    private var marketplaceLinks: some View {
        let links = card.map { currentCard in
            selection.enabledMarketplaces.compactMap {
                MarketplacePrintingLink(
                    marketplace: $0, card: currentCard, pricing: pricing,
                    cardTraderMapping: cardTraderMapping, preferences: marketplacePreferences
                )
            }
        } ?? []
        if !links.isEmpty {
            VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                Text(marketplacePreferences.linkOpening == .inApp
                    ? L10n.CardDetail.openInApp
                    : L10n.CardDetail.openInBrowser)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(appTheme.palette.textSecondary)
                    .textCase(.uppercase)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: PTLSpacing.sm) {
                        ForEach(links) { marketplaceLink($0) }
                    }
                    VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                        ForEach(links) { marketplaceLink($0) }
                    }
                }
            }
            .accessibilityIdentifier("cardDetail.marketHero.marketplaceLinks")
            .sheet(item: $presentedLink) { link in
                MarketplaceSafariView(url: link.url)
                    .ignoresSafeArea()
            }
        }
    }

    @ViewBuilder
    private func marketplaceLink(_ link: MarketplacePrintingLink) -> some View {
        let name = link.marketplace.displayName
        let label = Label(
            link.kind == .exactProduct ? L10n.CardDetail.openOnMarketplace(name) : L10n.CardDetail.searchOnMarketplace(name),
            systemImage: "arrow.up.right.square"
        )
        .font(.subheadline.weight(.semibold))
        Group {
            switch marketplacePreferences.linkOpening {
            case .browser:
                Link(destination: link.url) { label }
            case .inApp:
                Button {
                    presentedLink = MarketplaceLinkItem(
                        marketplace: link.marketplace, url: link.url
                    )
                } label: {
                    label
                }
            }
        }
        .buttonStyle(.bordered)
        .accessibilityIdentifier(
            "cardDetail.marketHero.open.\(link.marketplace.rawValue)"
        )
    }

    private func sourceChip(_ source: CardMarketSource) -> some View {
        let isBest = summary.best?.source == source
        return HStack(spacing: PTLSpacing.xs) {
            Image(systemName: source.systemImage)
                .font(.caption.weight(.semibold))
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: chipTitle(source))
                    .font(.caption.weight(.semibold))
                Text(verbatim: chipDetail(source))
                    .font(.caption2.monospacedDigit())
            }
            if isBest {
                Image(systemName: "checkmark.circle.fill")
                    .font(.caption.weight(.semibold))
            }
        }
        .foregroundStyle(
            isBest ? appTheme.palette.accentText : appTheme.palette.textSecondary
        )
        .padding(.horizontal, PTLSpacing.sm)
        .padding(.vertical, PTLSpacing.xs)
        .background(
            isBest ? appTheme.palette.accentSoft : appTheme.palette.tint,
            in: Capsule()
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            Text(verbatim: "\(chipTitle(source)): \(chipDetail(source))")
        )
    }

    private func chipTitle(_ source: CardMarketSource) -> String {
        source == .cardmarket
            ? "\(source.title) · \(L10n.CardDetail.cacheLabel)"
            : source.title
    }

    private func chipDetail(_ source: CardMarketSource) -> String {
        if let offer = summary.offer(for: source) {
            var detail = offer.amount.formatted(
                .currency(code: offer.currencyCode)
            )
            if let variant = offer.variantLabel, !variant.isEmpty {
                detail += " · \(variant)"
            }
            if source == .cardmarket, let updatedAt = offer.updatedAt {
                detail += " · \(updatedAt.formatted(date: .abbreviated, time: .omitted))"
            }
            return detail
        }
        switch source {
        case .cardTraderZero:
            if isLoadingCardTrader { return L10n.CardDetail.sourceLoading }
            switch cardTraderOutcome {
            case .disabled?, .noToken?:
                return L10n.CardDetail.sourceInactive
            case .needsConfirmation?:
                return L10n.CardDetail.sourceNeedsConfirmation
            case .mappingNotFound?:
                return L10n.CardDetail.sourceNotFound
            case .quote?:
                return L10n.CardDetail.sourceNoOffers
            case nil:
                return L10n.CardDetail.sourceUnavailable
            }
        case .cardmarket, .tcgPlayer:
            return L10n.CardDetail.sourceUnavailable
        }
    }

    // MARK: - Sparkline (real snapshots only)

    /// Homogeneous series of the winning source with the most real
    /// points. Zero amounts are dropped: they were never prices.
    private func historySeries(
        for best: CardMarketOffer
    ) -> DeepCollectionUseCase.PriceSeriesStats? {
        let usable = history.filter {
            $0.source == best.source.snapshotSource
                && $0.currencyCode.uppercased() == best.currencyCode.uppercased()
                && $0.amount.isFinite && $0.amount > 0
        }
        let series = DeepCollectionUseCase().priceSeries(snapshots: usable)
        // Prefer the winning printing's own series (e.g. holo) over
        // a longer series recorded for another variant.
        let matching = series.filter { $0.variantLabel == best.variantLabel }
        return (matching.isEmpty ? series : matching)
            .max { $0.points.count < $1.points.count }
    }

    @ViewBuilder
    private func sparklineSection(for best: CardMarketOffer) -> some View {
        let series = historySeries(for: best)
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            if let series, series.points.count >= 2,
               let first = series.first, let last = series.last {
                sparkline(series)
                HStack(spacing: PTLSpacing.sm) {
                    Text(L10n.CardDetail.historyPoints(series.points.count))
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                    Spacer()
                    if let change = series.change,
                       let percent = series.changePercent {
                        Text(verbatim: historyChangeText(
                            change: change, percent: percent,
                            currencyCode: best.currencyCode, since: first.capturedAt
                        ))
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(
                            change <= 0 ? appTheme.palette.successText : appTheme.palette.danger
                        )
                    }
                    Text(verbatim: last.capturedAt.formatted(
                        date: .abbreviated, time: .omitted
                    ))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(appTheme.palette.textSecondary)
                }
            } else if let point = series?.points.first {
                Text(L10n.CardDetail.historySinglePoint(
                    point.capturedAt.formatted(date: .abbreviated, time: .omitted)
                ))
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
            } else {
                Text(L10n.CardDetail.historyNone)
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
            }
        }
        .accessibilityIdentifier("cardDetail.marketHero.sparkline")
    }

    private func sparkline(
        _ series: DeepCollectionUseCase.PriceSeriesStats
    ) -> some View {
        Chart(series.points) { point in
            LineMark(
                x: .value("date", point.capturedAt),
                y: .value("amount", point.amount)
            )
            .foregroundStyle(appTheme.palette.accent)
            .interpolationMethod(.monotone)
            if point.id == series.points.last?.id {
                PointMark(
                    x: .value("date", point.capturedAt),
                    y: .value("amount", point.amount)
                )
                .foregroundStyle(appTheme.palette.accent)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartYScale(domain: sparklineDomain(series))
        .frame(height: 56)
        .accessibilityLabel(Text(L10n.CardDetail.historyChartLabel))
        .accessibilityValue(Text(verbatim: sparklineAccessibilityValue(series)))
    }

    /// Padded domain so a flat series still renders as a line, not
    /// a collapsed axis. Padding is display-only, never data.
    private func sparklineDomain(
        _ series: DeepCollectionUseCase.PriceSeriesStats
    ) -> ClosedRange<Double> {
        let amounts = series.points.map(\.amount)
        let low = amounts.min() ?? 0
        let high = amounts.max() ?? low
        let pad = max((high - low) * 0.15, high * 0.02, 0.01)
        return (low - pad) ... (high + pad)
    }

    private func sparklineAccessibilityValue(
        _ series: DeepCollectionUseCase.PriceSeriesStats
    ) -> String {
        guard let first = series.first, let last = series.last else { return "" }
        let firstText = first.amount.formatted(.currency(code: series.currencyCode))
        let lastText = last.amount.formatted(.currency(code: series.currencyCode))
        return "\(firstText) → \(lastText), "
            + L10n.CardDetail.historyPoints(series.points.count)
    }

    private func historyChangeText(
        change: Double, percent: Double, currencyCode: String, since: Date
    ) -> String {
        let sign = change > 0 ? "+" : ""
        let amount = change.formatted(.currency(code: currencyCode))
        let percentText = percent.formatted(
            .number.precision(.fractionLength(1)).sign(strategy: .always())
        )
        return L10n.CardDetail.historyChange(
            amount: "\(sign)\(amount)", percent: percentText,
            date: since.formatted(date: .abbreviated, time: .omitted)
        )
    }

    // MARK: - Comparison

    @ViewBuilder
    private func comparisonRows(best: CardMarketOffer) -> some View {
        if summary.offers.count > 1 {
            Divider()
            VStack(spacing: PTLSpacing.xs) {
                ForEach(summary.offers) { offer in
                    comparisonRow(offer, best: best)
                }
            }
            .accessibilityIdentifier("cardDetail.marketHero.comparison")
        }
    }

    private func comparisonRow(
        _ offer: CardMarketOffer, best: CardMarketOffer
    ) -> some View {
        HStack(spacing: PTLSpacing.sm) {
            Image(systemName: offer.source.systemImage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(
                    offer.id == best.id
                        ? appTheme.palette.accentText
                        : appTheme.palette.textSecondary
                )
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: chipTitle(offer.source))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(appTheme.palette.textPrimary)
                if let variant = offer.variantLabel, !variant.isEmpty {
                    Text(verbatim: variant)
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
            }
            Spacer()
            if offer.id == best.id {
                bestBadge
            } else if let delta = summary.delta(of: offer), delta > 0 {
                Text(L10n.CardDetail.vsBest(
                    "+\(delta.formatted(.currency(code: offer.currencyCode)))"
                ))
                .font(.caption.monospacedDigit())
                .foregroundStyle(appTheme.palette.textSecondary)
            }
            Text(offer.amount, format: .currency(code: offer.currencyCode))
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(appTheme.palette.textPrimary)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Loading skeleton

    private var heroSkeleton: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.md) {
            skeletonBlock(width: 110, height: 12)
            skeletonBlock(width: 170, height: 40)
            HStack(spacing: PTLSpacing.xs) {
                skeletonBlock(width: 150, height: 38, cornerRadius: PTLCornerRadius.pill)
                skeletonBlock(width: 170, height: 38, cornerRadius: PTLCornerRadius.pill)
            }
            skeletonBlock(width: nil, height: 56)
        }
        .accessibilityLabel(Text(L10n.CardDetail.pricesLoading))
        .accessibilityIdentifier("cardDetail.marketHero.loading")
    }

    private func skeletonBlock(
        width: CGFloat?, height: CGFloat,
        cornerRadius: CGFloat = PTLCornerRadius.sm
    ) -> some View {
        RoundedRectangle(cornerRadius: cornerRadius)
            .fill(appTheme.palette.surfaceMuted)
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
            .ptlShimmer()
    }
}

#Preview {
    CardMarketHeroView(
        pricing: CardPricing(
            variantID: "sv1-1_it-IT", language: .appDefault, sourceProvider: .tcgDex,
            refreshedAt: "2026-12-19T10:00:00Z",
            entries: [
                CardPriceEntry(
                    market: .cardmarket, currencyCode: "EUR",
                    updatedAt: "2026-12-19T10:00:00Z",
                    low: 12.50, average: 15.20, trend: 14.90
                ),
                CardPriceEntry(
                    market: .tcgPlayer, currencyCode: "USD",
                    low: 13.00, marketPrice: 16.40
                )
            ]
        ),
        cardTraderOutcome: nil,
        isLoadingPricing: false,
        isLoadingCardTrader: false,
        history: []
    ) {
        EmptyView()
    }
    .padding()
}
