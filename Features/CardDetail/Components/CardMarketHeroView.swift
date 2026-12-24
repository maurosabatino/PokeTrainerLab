import Charts
import Foundation
import PokeTrainerLabDomain
import SwiftUI
import UIKit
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

    /// Production inline price: the provider bucket must resolve to this
    /// exact physical finish, even if the TCGdex price record is base-scoped.
    static func minimumListing(
        for card: PokemonCard, variants: [PokemonCard], pricing: CardPricing?,
        cardTraderOutcome: CardTraderQuoteOutcome?, selection: MarketplaceCatalogSelection,
        now: Date = .now
    ) -> CardMarketOffer? {
        var offers: [CardMarketOffer] = []
        if selection.isCardTraderEnabled, case let .quote(quote) = cardTraderOutcome,
           now.timeIntervalSince(quote.fetchedAt) >= 0,
           now.timeIntervalSince(quote.fetchedAt) <= CardTraderQuote.deviceCacheTTL,
           let amount = usableAmount(quote.minimumZeroPriceEUR) {
            offers.append(.init(source: .cardTraderZero, amount: amount, currencyCode: "EUR",
                                variantLabel: nil, updatedAt: quote.fetchedAt))
        }
        let rows = CardMarketPrintingProjection(card: card, variants: variants)
            .rows(from: pricing, selection: selection)
        for row in rows where row.card.identity.variantID == card.identity.variantID {
            let entry = row.entry
            guard let amount = usableAmount(entry.low), let date = entry.updatedAt.flatMap(parseISODate),
                  now.timeIntervalSince(date) >= 0, now.timeIntervalSince(date) <= 48 * 3600 else { continue }
            offers.append(.init(source: entry.market == .cardmarket ? .cardmarket : .tcgPlayer,
                                amount: amount, currencyCode: entry.currencyCode,
                                variantLabel: entry.variant, updatedAt: date))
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

/// The finish is a catalog property, not the label of a marketplace bucket.
enum CardMarketHeroFinish {
    static func label(_ card: PokemonCard, among variants: [PokemonCard]) -> String {
        if variants.count > 1, let subtitle = CardPrintingPresentation.railSubtitle(for: card, among: variants) {
            return subtitle
        }
        if let finish = CardPrintingPresentation.finishLabel(for: card) { return finish }
        return card.foil == nil
            ? String(localized: "my_collection.filter.finish.regular")
            : String(localized: "printing.presentation.printing")
    }
}

/// Compact market layout: real physical finishes, separate provider
/// currencies, and a single selected historical series.
struct CardMarketHeroView<WatchContent: View>: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.priceWatchRepository) private var priceWatchRepository

    let pricing: CardPricing?
    let cardTraderOutcome: CardTraderQuoteOutcome?
    let isLoadingPricing: Bool
    let isLoadingCardTrader: Bool
    let history: [PriceSnapshot]
    var card: PokemonCard?
    var variants: [PokemonCard] = []
    var cardTraderMapping: CardTraderMapping?
    var marketplacePreferences: MarketplacePreferences = .default
    var catalog: MarketplaceCatalog = .international
    var pricingError: String?
    var cardTraderError: String?
    var cardTraderAvailable = false
    var fallbackLanguageCode: String?
    var historyAvailable = false
    let onRefresh: () async -> Void
    let onRefreshCardTrader: () async -> Void
    let onConfirmCardTrader: (CardTraderMappingCandidate, CardTraderCardReference) async -> Void
    @ViewBuilder let watchContent: () -> WatchContent

    @State private var presentedLink: MarketplaceLinkItem?

    private var selection: MarketplaceCatalogSelection {
        marketplacePreferences.selection(for: catalog)
    }

    private var actualVariants: [PokemonCard] {
        guard let card else { return [] }
        let identity = CardPrintingIdentity(card: card)
        var seen = Set<String>()
        return ([card] + variants).filter {
            CardPrintingIdentity(card: $0) == identity && seen.insert($0.identity.variantID).inserted
        }
    }

    private var projection: CardMarketPrintingProjection? {
        card.map { CardMarketPrintingProjection(card: $0, variants: actualVariants) }
    }

    private var rows: [CardMarketPrintingProjection.Row] {
        projection?.rows(from: pricing, selection: selection) ?? []
    }

    private var quote: CardTraderQuote? {
        guard selection.isCardTraderEnabled, case let .quote(value) = cardTraderOutcome,
              value.condition == marketplacePreferences.minimumCondition.cardTraderCondition,
              value.languageCode == (marketplacePreferences.primaryLanguageCode ?? fallbackLanguageCode),
              !isLoadingCardTrader, cardTraderError == nil else { return nil }
        let age = Date.now.timeIntervalSince(value.fetchedAt)
        guard age >= 0, age <= CardTraderQuote.deviceCacheTTL else { return nil }
        return value
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.md) {
            finishSummary
                .accessibilityIdentifier("cardDetail.marketHero")
            ForEach(actualVariants, id: \.identity.variantID) { printing in
                let entries = rows.filter { $0.card.identity.variantID == printing.identity.variantID }
                if entries.contains(where: { $0.entry.market == .cardmarket })
                    || (printing.identity.variantID == card?.identity.variantID && selection.hasAnyEnabled) {
                    marketplaceCard(printing, entries: entries)
                }
            }
            if historyAvailable {
                CardMarketHistorySection(
                    snapshots: projection?.history(from: history, selection: selection, pricing: pricing) ?? [],
                    variants: actualVariants, selectedCard: card
                )
            }
            tcgPlayerSection
            sourceNote
            if priceWatchRepository != nil, selection.hasAnyEnabled {
                PTLCardContainer {
                    VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                        Label(L10n.CardDetail.watchThresholdTitle, systemImage: "bell")
                            .font(.headline)
                        watchContent()
                    }
                }
            }
            if let pricingError {
                Label(pricingError, systemImage: "wifi.exclamationmark")
                    .font(.footnote)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
        }
        .sheet(item: $presentedLink) { link in
            MarketplaceSafariView(url: link.url)
                .ignoresSafeArea()
        }
    }

    // MARK: - Selected finish and actual minima

    private var finishSummary: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            if let card {
                HStack(alignment: .firstTextBaseline, spacing: PTLSpacing.xs) {
                    Label(CardMarketHeroFinish.label(card, among: actualVariants), systemImage: "sparkles")
                        .font(.headline)
                        .accessibilityIdentifier("cardDetail.market.finish")
                    Spacer(minLength: PTLSpacing.xs)
                    Text(actualVariants.count == 1
                         ? String(localized: "card_detail.market.finish_one")
                         : String(format: String(localized: "card_detail.market.finish_count"), actualVariants.count))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(appTheme.palette.textSecondary)
                        .textCase(.uppercase)
                }
            }
            let cm = rows.first { $0.card.identity.variantID == card?.identity.variantID
                && $0.entry.market == .cardmarket && CardMarketPrintingProjection.positive($0.entry.low) != nil }
            let ct = quote?.minimumZeroPriceEUR
            let tcg = rows.first { $0.card.identity.variantID == card?.identity.variantID
                && $0.entry.market == .tcgPlayer && CardMarketPrintingProjection.positive($0.entry.low) != nil }
            if cm != nil || ct != nil {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: PTLSpacing.md) {
                        minimumTiles(cardmarket: cm?.entry, cardTrader: ct)
                    }
                    VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                        minimumTiles(cardmarket: cm?.entry, cardTrader: ct)
                    }
                }
            } else if let tcg, let amount = CardMarketPrintingProjection.positive(tcg.entry.low) {
                minimumTile(title: "TCGplayer", amount: amount, currency: tcg.entry.currencyCode)
            } else {
                Text(isLoadingPricing || isLoadingCardTrader ? L10n.CardDetail.pricesLoading : L10n.CardDetail.noPriceHint)
                    .font(.subheadline)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
        }
    }

    @ViewBuilder
    private func minimumTiles(cardmarket: CardPriceEntry?, cardTrader: Double?) -> some View {
        if let cardmarket, let amount = CardMarketPrintingProjection.positive(cardmarket.low) {
            minimumTile(title: String(localized: "card_detail.market.cardmarket_min"),
                        amount: amount, currency: cardmarket.currencyCode)
        }
        if let cardTrader = CardMarketPrintingProjection.positive(cardTrader) {
            if cardmarket != nil { Divider().frame(height: 40) }
            minimumTile(title: "CardTrader Zero", amount: cardTrader, currency: "EUR")
        }
    }

    private func minimumTile(title: String, amount: Double, currency: String) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(appTheme.palette.textSecondary)
            Text(amount, format: .currency(code: currency))
                .font(.title2.weight(.bold).monospacedDigit())
                .foregroundStyle(appTheme.palette.textPrimary)
        }
        .fixedSize(horizontal: true, vertical: false)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Provider tables and links

    private func marketplaceCard(_ printing: PokemonCard, entries: [CardMarketPrintingProjection.Row]) -> some View {
        let isSelected = printing.identity.variantID == card?.identity.variantID
        let cardmarket = entries.filter { $0.entry.market == .cardmarket }
        return PTLCardContainer {
            VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                if !isSelected {
                    Text(CardMarketHeroFinish.label(printing, among: actualVariants))
                        .font(.headline)
                }
                if selection.isCardmarketEnabled, isSelected || !cardmarket.isEmpty {
                    if cardmarket.isEmpty {
                        providerHeader(.cardmarket, currency: "EUR", printing: printing)
                        Text(isLoadingPricing ? L10n.CardDetail.pricesLoading
                             : pricing?.cardmarketIdentityUnverified == true
                                ? L10n.CardDetail.cardmarketIdentityUnverified : L10n.CardDetail.noPrices)
                            .font(.caption)
                            .foregroundStyle(appTheme.palette.textSecondary)
                    } else {
                        ForEach(cardmarket) { row in
                            providerHeader(.cardmarket, currency: row.entry.currencyCode, printing: printing)
                            CardPriceMetricTable(entry: row.entry)
                        }
                    }
                }
                if isSelected && selection.isCardTraderEnabled {
                    if selection.isCardmarketEnabled { Divider() }
                    providerHeader(.cardTraderZero, currency: "EUR", printing: printing)
                    if let quote, let amount = CardMarketPrintingProjection.positive(quote.minimumZeroPriceEUR) {
                        CardMarketMetricRow(title: String(localized: "card_detail.market.minimum_offer"),
                                            amount: amount, currency: "EUR")
                        Text([quote.languageCode.uppercased(), L10n.CardTrader.conditionLabel(quote.condition),
                              quote.fetchedAt.formatted(date: .abbreviated, time: .shortened)]
                            .joined(separator: " · "))
                            .font(.caption)
                            .foregroundStyle(appTheme.palette.textSecondary)
                    } else {
                        Text(isLoadingCardTrader ? L10n.CardDetail.pricesLoading : L10n.CardDetail.noPrices)
                            .font(.caption)
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                    if cardTraderAvailable {
                        // Retain original diagnostics, refresh, match-confirmation
                        // and offer counts without taking over the compact card.
                        if case .needsConfirmation? = cardTraderOutcome {
                            quoteDetails
                        } else {
                            DisclosureGroup(String(localized: "card_detail.market.more_details")) {
                                quoteDetails
                                    .padding(.top, PTLSpacing.xs)
                            }
                            .font(.caption.weight(.medium))
                        }
                    }
                }
            }
        }
    }

    private var quoteDetails: some View {
        CardTraderQuoteView(
            outcome: cardTraderOutcome, isLoading: isLoadingCardTrader,
            errorMessage: cardTraderError,
            onRefresh: onRefreshCardTrader, onConfirm: onConfirmCardTrader
        )
    }

    @ViewBuilder
    private func providerHeader(_ source: CardMarketSource, currency: String, printing: PokemonCard) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: PTLSpacing.xs) {
                providerTitle(source, currency: currency)
                Spacer(minLength: PTLSpacing.xs)
                providerLink(source, printing: printing)
            }
            VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                providerTitle(source, currency: currency)
                providerLink(source, printing: printing)
            }
        }
    }

    private func providerTitle(_ source: CardMarketSource, currency: String) -> some View {
        HStack(spacing: PTLSpacing.xxs) {
            MarketplaceBrandTitle(source: source)
            Text(currency)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(appTheme.palette.textSecondary)
                .padding(.horizontal, PTLSpacing.xs)
                .padding(.vertical, PTLSpacing.xxs)
                .background(appTheme.palette.border.opacity(0.35), in: Capsule())
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func providerLink(_ source: CardMarketSource, printing: PokemonCard) -> some View {
        let marketplace: MarketplaceSearch = source == .cardmarket ? .cardmarket : .cardTrader
        if let link = MarketplacePrintingLink(
            marketplace: marketplace, card: printing, pricing: pricing,
            cardTraderMapping: printing.identity.variantID == card?.identity.variantID ? cardTraderMapping : nil,
            preferences: marketplacePreferences
        ) {
            let label = HStack(spacing: PTLSpacing.xxs) {
                Text(link.kind == .exactProduct
                    ? String(localized: "card_detail.market.open")
                    : String(localized: "card_detail.market.search"))
                Image(systemName: "arrow.up.right")
            }
            .font(.caption.weight(.semibold))
            Group {
                if marketplacePreferences.linkOpening == .browser {
                    Link(destination: link.url) { label }
                } else {
                    Button {
                        presentedLink = MarketplaceLinkItem(marketplace: marketplace, url: link.url)
                    } label: { label }
                }
            }
            .buttonStyle(.glass)
            .accessibilityLabel(link.kind == .exactProduct
                                ? L10n.CardDetail.openOnMarketplace(marketplace.displayName)
                                : L10n.CardDetail.searchOnMarketplace(marketplace.displayName))
            .accessibilityIdentifier("cardDetail.marketHero.open.\(marketplace.rawValue)")
        }
    }

    @ViewBuilder
    private var tcgPlayerSection: some View {
        let entries = rows.filter { $0.entry.market == .tcgPlayer }
        if !entries.isEmpty {
            ForEach(entries) { row in
                PTLCardContainer {
                    DisclosureGroup {
                        CardPriceMetricTable(entry: row.entry)
                            .padding(.top, PTLSpacing.xs)
                    } label: {
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                                Text("TCGplayer · " + row.entry.currencyCode)
                                    .font(.subheadline.weight(.semibold))
                                if actualVariants.count > 1 {
                                    Text(CardMarketHeroFinish.label(row.card, among: actualVariants))
                                        .font(.caption)
                                        .foregroundStyle(appTheme.palette.textSecondary)
                                }
                            }
                            Spacer(minLength: PTLSpacing.xs)
                            if let amount = CardMarketPrintingProjection.positive(row.entry.marketPrice)
                                ?? CardMarketPrintingProjection.positive(row.entry.low) {
                                Text(amount, format: .currency(code: row.entry.currencyCode))
                                    .font(.subheadline.weight(.semibold).monospacedDigit())
                            }
                        }
                    }
                }
            }
        }
    }

    private var sourceNote: some View {
        HStack(alignment: .top, spacing: PTLSpacing.sm) {
            Text(L10n.CardDetail.pricingScope)
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
            Spacer(minLength: PTLSpacing.xs)
            if isLoadingPricing {
                ProgressView()
            } else {
                Button {
                    Task { await onRefresh() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.glass)
                .accessibilityLabel(L10n.CardDetail.refreshPrices)
            }
        }
    }
}

/// Optional original brand resources retrieved explicitly by
/// scripts/fetch-marketplace-logos.sh. Fresh/offline builds work without
/// them and show the full accessible source name instead.
private struct MarketplaceBrandTitle: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var appTheme
    let source: CardMarketSource

    var body: some View {
        HStack(spacing: PTLSpacing.xxs) {
            if let image = UIImage(named: assetName) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: source == .cardmarket ? 112 : 108, height: 22)
                    .padding(source == .cardTraderZero && colorScheme == .light ? PTLSpacing.xxs : 0)
                    .background(brandContrast, in: RoundedRectangle(cornerRadius: 4))
                    .accessibilityHidden(true)
                if source == .cardTraderZero {
                    Text(verbatim: "Zero")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(appTheme.palette.accentText)
                }
            } else {
                Text(source.title)
                    .font(.subheadline.weight(.semibold))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(source.title)
    }

    private var brandContrast: Color {
        source == .cardTraderZero && colorScheme == .light
            ? Color(red: 0.06, green: 0.08, blue: 0.13) : .clear
    }

    private var assetName: String {
        source == .cardmarket
            ? (colorScheme == .dark ? "MarketplaceCardmarketWhite" : "MarketplaceCardmarketBlack")
            : "MarketplaceCardTraderDark"
    }
}

#Preview {
    CardMarketHeroView(
        pricing: nil, cardTraderOutcome: nil, isLoadingPricing: false, isLoadingCardTrader: false,
        history: [], onRefresh: {}, onRefreshCardTrader: {}, onConfirmCardTrader: { _, _ in }
    ) {
        EmptyView()
    }
    .padding()
}
