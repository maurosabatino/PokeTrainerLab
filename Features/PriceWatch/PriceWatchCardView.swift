import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// The dedicated watch card, shared by the list and the mosaic so both
/// presentations say the same thing in the same order: artwork first,
/// then name, set, Zero price, cached price, threshold and the
/// below-threshold state. Every text line reserves its space, so all
/// cards in a presentation are the same height whatever the name
/// length or price state. The card itself is pure presentation: the
/// parent wraps it in the tap target (card detail) and overlays
/// `PriceWatchCardOverflowMenu` for the secondary actions.
struct PriceWatchCardView: View {
    @Environment(\.appTheme) private var appTheme

    let item: PriceWatchItem
    let summary: CardSummary?
    let cachedPriceEUR: Double?
    let cardTraderState: PriceWatchCardTraderState
    let isBelowThreshold: Bool
    let layout: PTLCollectionLayout
    /// Marketplace visibility for this watch's catalog: a disabled
    /// source's line reads as hidden, never as a stale price or a
    /// dash that looks like missing data.
    var selection: MarketplaceCatalogSelection = MarketplaceCatalogSelection()

    var body: some View {
        Group {
            if layout == .grid {
                gridCard
            } else {
                listCard
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ptlCardSurface(
            background: appTheme.palette.surface,
            cornerRadius: appTheme.gridCardRadius,
            // One shadow per cell (slice J): the artwork carries
            // it, the surface adds no second offscreen pass.
            shadow: .none
        )
        .contentShape(RoundedRectangle(cornerRadius: appTheme.gridCardRadius))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var gridCard: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            artwork
            nameText(font: PTLTypography.subheadlineSemibold)
            setText
            priceLines(font: PTLTypography.captionSemibold)
            statusBadge
        }
        .padding(PTLSpacing.sm)
    }

    private var listCard: some View {
        HStack(alignment: .top, spacing: PTLSpacing.md) {
            artwork
                .frame(width: 96)
            VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                nameText(font: PTLTypography.headline)
                    // Room for the overflow menu in the top corner.
                    .padding(.trailing, PTLSpacing.xl)
                setText
                priceLines(font: PTLTypography.subheadlineSemibold)
                statusBadge
            }
            Spacer(minLength: 0)
        }
        .padding(PTLSpacing.md)
    }

    // MARK: - Artwork

    /// The card artwork is the protagonist: full column width in the
    /// mosaic, a large thumbnail in the list. While it loads the slot
    /// shows a static placeholder (no per-cell shimmer animation
    /// while scrolling, slice J); a printing with no artwork (or a failed
    /// load) keeps the honest set/number placeholder instead.
    private var artwork: some View {
        Group {
            if let url = summary?.images.front {
                CachedAsyncImage(url: url, bucket: .thumbnail) { phase in
                    switch phase {
                    case .empty:
                        placeholderShape // static: no per-cell shimmer animation while scrolling (slice J)
                    case let .success(image):
                        image
                            .resizable()
                            .scaledToFit()
                    case .failure:
                        artworkPlaceholder
                    @unknown default:
                        artworkPlaceholder
                    }
                }
            } else {
                artworkPlaceholder
            }
        }
        .aspectRatio(0.716, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: PTLCornerRadius.sm))
        .ptlCardArtworkShadow(elevated: showsBelowThreshold)
        .accessibilityHidden(true)
    }

    private var placeholderShape: some View {
        RoundedRectangle(cornerRadius: PTLCornerRadius.sm)
            .fill(appTheme.palette.accentSoft)
    }

    private var artworkPlaceholder: some View {
        placeholderShape.overlay {
            VStack(spacing: PTLSpacing.xs) {
                Image(systemName: "rectangle.stack")
                    .font(.title3)
                    .foregroundStyle(appTheme.palette.accentText)
                Text(verbatim: setLineText)
                    .font(PTLTypography.captionSemibold)
                    .foregroundStyle(appTheme.palette.accentText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(PTLSpacing.xs)
        }
    }

    // MARK: - Essential lines

    private func nameText(font: Font) -> some View {
        Text(item.cardName)
            .font(font)
            .foregroundStyle(appTheme.palette.textPrimary)
            .lineLimit(2, reservesSpace: true)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var setText: some View {
        Text(verbatim: setLineText)
            .font(PTLTypography.caption)
            .foregroundStyle(appTheme.palette.textSecondary)
            .lineLimit(1, reservesSpace: true)
            .minimumScaleFactor(0.8)
    }

    private var setLineText: String {
        if let summary {
            let abbreviation = summary.setAbbreviation.isEmpty
                ? summary.setCode.uppercased()
                : summary.setAbbreviation
            return "\(abbreviation) · \(summary.collectorNumber.full)"
        }
        return "\(item.setCode.uppercased()) · \(item.collectorNumber)"
    }

    /// Zero, cache, threshold: three one-line rows in both layouts.
    /// A missing price is a dash, never a 0,00 EUR and never a blank
    /// that would change the card height.
    private func priceLines(font: Font) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
            priceLine(zeroText, isPriced: validZeroPriceEUR != nil,
                      isBelow: isBelow(validZeroPriceEUR), font: font)
            priceLine(cacheText, isPriced: validCachedPriceEUR != nil,
                      isBelow: isBelow(validCachedPriceEUR), font: font)
            Text(thresholdText)
                .font(font)
                .foregroundStyle(appTheme.palette.textSecondary)
                .lineLimit(1, reservesSpace: true)
                .minimumScaleFactor(0.75)
        }
    }

    private func priceLine(
        _ text: String, isPriced: Bool, isBelow: Bool, font: Font
    ) -> some View {
        Text(text)
            .font(font)
            .foregroundStyle(priceColor(isPriced: isPriced, isBelow: isBelow))
            .lineLimit(1, reservesSpace: true)
            .minimumScaleFactor(0.75)
    }

    private func priceColor(isPriced: Bool, isBelow: Bool) -> Color {
        if isBelow { return appTheme.palette.successText }
        return isPriced
            ? appTheme.palette.textPrimary
            : appTheme.palette.textSecondary
    }

    /// Below-threshold state as a mint badge. The badge always
    /// reserves its height (invisible when not below) so mosaic rows
    /// and list rows stay normalized.
    private var statusBadge: some View {
        Label(L10n.PriceWatch.belowThreshold, systemImage: "arrow.down.circle.fill")
            .font(PTLTypography.badge)
            .foregroundStyle(appTheme.palette.successText)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, PTLSpacing.xs)
            .padding(.vertical, PTLSpacing.xxs)
            .background(appTheme.palette.successSoft, in: Capsule())
            .opacity(showsBelowThreshold ? 1 : 0)
            .accessibilityHidden(!showsBelowThreshold)
    }

    // MARK: - Price validity (zero/absent is "no price")

    private var validCachedPriceEUR: Double? {
        guard selection.isCardmarketEnabled,
              let cachedPriceEUR, cachedPriceEUR.isFinite,
              cachedPriceEUR > 0 else { return nil }
        return cachedPriceEUR
    }

    private var validZeroPriceEUR: Double? {
        guard selection.isCardTraderEnabled,
              case .price(let price) = cardTraderState,
              price.isFinite, price > 0 else { return nil }
        return price
    }

    private var validThresholdEUR: Double? {
        guard item.thresholdEUR.isFinite, item.thresholdEUR > 0 else {
            return nil
        }
        return item.thresholdEUR
    }

    private func isBelow(_ priceEUR: Double?) -> Bool {
        guard let priceEUR, let validThresholdEUR else { return false }
        return priceEUR <= validThresholdEUR
    }

    private var showsBelowThreshold: Bool {
        isBelowThreshold
            && (isBelow(validCachedPriceEUR) || isBelow(validZeroPriceEUR))
    }

    private var zeroText: String {
        guard selection.isCardTraderEnabled else {
            return L10n.PriceWatch.zeroHidden
        }
        switch cardTraderState {
        case .price:
            guard let validZeroPriceEUR else {
                return L10n.PriceWatch.zeroNoOffers
            }
            return L10n.CardTrader.watchPrice(
                validZeroPriceEUR.formatted(.currency(code: "EUR"))
            )
        case .noZeroOffers:
            return L10n.PriceWatch.zeroNoOffers
        case .needsConfirmation:
            return L10n.PriceWatch.zeroNeedsConfirmation
        case .mappingNotFound:
            return L10n.PriceWatch.zeroNotFound
        case .notChecked:
            return L10n.CardTrader.watchPrice("—")
        }
    }

    private var cacheText: String {
        guard selection.isCardmarketEnabled else {
            return L10n.PriceWatch.cacheHidden
        }
        guard let validCachedPriceEUR else {
            return L10n.PriceWatch.cachePrice("—")
        }
        return L10n.PriceWatch.cachePrice(
            validCachedPriceEUR.formatted(.currency(code: "EUR"))
        )
    }

    private var thresholdText: String {
        guard let validThresholdEUR else {
            return L10n.PriceWatch.thresholdValue("—")
        }
        return L10n.PriceWatch.thresholdValue(
            validThresholdEUR.formatted(.currency(code: "EUR"))
        )
    }

    private var accessibilityText: String {
        var parts = [item.cardName, setLineText, zeroText]
        if validCachedPriceEUR != nil || !selection.isCardmarketEnabled {
            parts.append(cacheText)
        } else {
            parts.append(L10n.PriceWatch.noCachedPrice)
        }
        parts.append(thresholdText)
        if showsBelowThreshold {
            parts.append(L10n.PriceWatch.belowThreshold)
        }
        return parts.joined(separator: ", ")
    }
}

/// Secondary actions for one watch card, behind the overflow menu so
/// the card itself stays artwork + essentials and the tap stays card
/// detail: edit threshold, confirm the CardTrader printing when the
/// mapping is ambiguous, marketplace search, remove. The same content
/// backs the context menu.
struct PriceWatchCardOverflowMenu: View {
    @Environment(\.appTheme) private var appTheme

    let item: PriceWatchItem
    let showsConfirmPrinting: Bool
    var marketplacePreferences: MarketplacePreferences = .default
    let onEditThreshold: () -> Void
    let onConfirmPrinting: () -> Void
    let onRemove: () -> Void
    /// Presents an in-app marketplace link (the parent owns the
    /// sheet); nil falls back to a plain browser link.
    var onOpenMarketplaceLink: ((MarketplaceLinkItem) -> Void)?

    var body: some View {
        Menu {
            PriceWatchCardMenuContent(
                item: item,
                showsConfirmPrinting: showsConfirmPrinting,
                marketplacePreferences: marketplacePreferences,
                onEditThreshold: onEditThreshold,
                onConfirmPrinting: onConfirmPrinting,
                onRemove: onRemove,
                onOpenMarketplaceLink: onOpenMarketplaceLink
            )
        } label: {
            Image(systemName: "ellipsis.circle.fill")
                .font(.title3)
                .foregroundStyle(appTheme.palette.accentText)
                .padding(PTLSpacing.xxs)
                .background(
                    appTheme.palette.surface.opacity(0.92), in: Circle()
                )
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("\(L10n.Common.moreActions), \(item.cardName)")
        .accessibilityIdentifier("prices.watch.cardMenu")
    }
}

/// Menu rows shared by the overflow menu and the context menu.
/// Marketplace rows are only the ones enabled for this watch's
/// catalog, opening in-app or in the browser per preference.
struct PriceWatchCardMenuContent: View {
    let item: PriceWatchItem
    let showsConfirmPrinting: Bool
    var marketplacePreferences: MarketplacePreferences = .default
    let onEditThreshold: () -> Void
    let onConfirmPrinting: () -> Void
    let onRemove: () -> Void
    var onOpenMarketplaceLink: ((MarketplaceLinkItem) -> Void)?

    private var marketplaceLinks: [(MarketplaceSearch, URL)] {
        marketplacePreferences.selection(for: item.language)
            .enabledMarketplaces.compactMap { marketplace in
                marketplace.searchURL(
                    cardName: item.cardName,
                    preferences: marketplacePreferences
                ).map { (marketplace, $0) }
            }
    }

    @ViewBuilder
    var body: some View {
        Button(action: onEditThreshold) {
            Label(L10n.PriceWatch.updateThreshold, systemImage: "bell")
        }
        if showsConfirmPrinting {
            Button(action: onConfirmPrinting) {
                Label(
                    L10n.PriceWatch.confirmPrinting,
                    systemImage: "checkmark.circle"
                )
            }
        }
        if !marketplaceLinks.isEmpty {
            Divider()
            ForEach(marketplaceLinks, id: \.0) { marketplace, url in
                marketplaceLinkRow(marketplace, url: url)
            }
        }
        Divider()
        Button(role: .destructive, action: onRemove) {
            Label(L10n.PriceWatch.remove, systemImage: "trash")
        }
    }

    @ViewBuilder
    private func marketplaceLinkRow(
        _ marketplace: MarketplaceSearch, url: URL
    ) -> some View {
        let label = Label(
            L10n.Decks.Shopping.searchOn(marketplace.displayName),
            systemImage: "arrow.up.right.square"
        )
        if marketplacePreferences.linkOpening == .inApp,
           let onOpenMarketplaceLink {
            Button {
                onOpenMarketplaceLink(MarketplaceLinkItem(
                    marketplace: marketplace, url: url
                ))
            } label: {
                label
            }
        } else {
            Link(destination: url) { label }
        }
    }
}

#Preview {
    let item = PriceWatchItem(
        variantID: "preview-gengar", cardName: "Gengar ex",
        setCode: "30c", collectorNumber: "154", language: .appDefault,
        hasStoredPricingSource: true, thresholdEUR: 46
    )
    let summary = CardSummary(
        id: item.variantID,
        identity: CardIdentity(
            variantID: item.variantID, functionalCardID: "gengar-ex",
            deckLimitID: "gengar-ex", localizedNameKey: "gengar-ex"
        ),
        name: item.cardName, cardType: .pokemon, language: .appDefault,
        setCode: item.setCode, setAbbreviation: "30C",
        collectorNumber: CollectorNumber(
            full: "154/198", numerator: "154", denominator: "198",
            numeric: 154
        ),
        sourceProvider: .tcgDex, images: CardImages(front: nil)
    )
    ScrollView {
        VStack(spacing: PTLSpacing.md) {
            PriceWatchCardView(
                item: item, summary: summary, cachedPriceEUR: 44.10,
                cardTraderState: .price(49.63), isBelowThreshold: true,
                layout: .list
            )
            HStack(alignment: .top, spacing: PTLSpacing.sm) {
                PriceWatchCardView(
                    item: item, summary: summary, cachedPriceEUR: nil,
                    cardTraderState: .notChecked, isBelowThreshold: false,
                    layout: .grid
                )
                PriceWatchCardView(
                    item: item, summary: nil, cachedPriceEUR: 0,
                    cardTraderState: .noZeroOffers,
                    isBelowThreshold: false, layout: .grid
                )
            }
        }
        .padding()
    }
}
