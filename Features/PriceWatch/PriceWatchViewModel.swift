import Foundation
import Observation
import PokeTrainerLabDomain

/// What the watch card can honestly say about the CardTrader Zero
/// price. Typed state, so the card renders one essential line per case
/// instead of re-deriving it from the raw quote outcome: a quote with
/// no really-priced Zero offer is `noZeroOffers`, never a price, and
/// disabled/no-token/not-yet-refreshed collapse to `notChecked`.
enum PriceWatchCardTraderState: Equatable {
    case notChecked
    case price(Double)
    case noZeroOffers
    case needsConfirmation
    case mappingNotFound
}

/// Watchlist state. Prices are read from the existing pricing cache;
/// `refreshPrices()` reuses the existing TCGDex provider per watched card
/// (the same route Card Detail uses) and only then evaluates alerts and
/// optional local notifications. No new network source, no scraping.
/// Artwork and card-detail navigation come from one batch
/// `CardSummary` lookup for exactly the watched variant IDs (never the
/// full catalog), matched on `(variantID, language)`.
///
/// Marketplace preferences (Settings > Prezzi) apply per catalog,
/// from the watched printing's language: a disabled marketplace is
/// not fetched on refresh, not evaluated against the threshold, not
/// notified and not linked. The view keeps `marketplacePreferences`
/// live from the shared store, so toggling in Settings re-gates the
/// cards without a reload; stored prices stay, only their use is
/// gated, so re-enabling restores them.
@Observable
@MainActor
final class PriceWatchViewModel {
    private(set) var items: [PriceWatchItem] = []
    private(set) var summariesByVariantID: [String: CardSummary] = [:]
    private(set) var pricingByVariantID: [String: CardPricing] = [:]
    private(set) var errorMessage: String?
    /// True only until the first load lands: the screen shows a
    /// shimmer skeleton shaped like the cards, never the empty state
    /// or a spinner. Later loads/refreshes keep content on screen.
    private(set) var isLoading = true
    private(set) var isRefreshing = false
    private(set) var notificationsEnabled = false
    /// CardTrader Zero outcomes per watched card, filled on the same
    /// user-started refresh as the Cardmarket cache. Empty (and no
    /// network) while CardTrader is off or has no token.
    private(set) var cardTraderOutcomes: [String: CardTraderQuoteOutcome] = [:]
    private(set) var cardTraderErrorMessage: String?
    private(set) var marketplacePreferences: MarketplacePreferences

    private let repository: PriceWatchRepository
    private let cardRepository: CardRepository?
    private let pricingProvider: (any CardPricingProvider)?
    private let cardTraderWorkspace: CardTraderWorkspace?
    private let cardTraderEvaluator = EvaluateCardTraderWatchUseCase()
    private let notificationService: PriceWatchNotificationService
    private let evaluator = EvaluatePriceWatchUseCase()
    private let logger: AppLogger?

    init(
        repository: PriceWatchRepository,
        cardRepository: CardRepository? = nil,
        pricingProvider: (any CardPricingProvider)? = nil,
        cardTraderWorkspace: CardTraderWorkspace? = nil,
        marketplacePreferences: MarketplacePreferences = .default,
        notificationService: PriceWatchNotificationService = PriceWatchNotificationService(),
        logger: AppLogger? = nil
    ) {
        self.repository = repository
        self.cardRepository = cardRepository
        self.pricingProvider = pricingProvider
        self.cardTraderWorkspace = cardTraderWorkspace
        self.marketplacePreferences = marketplacePreferences
        self.notificationService = notificationService
        self.logger = logger
        notificationsEnabled = notificationService.isOptedIn
    }

    var alerts: [PriceWatchAlert] {
        evaluator.execute(
            items: items, pricingByVariantID: pricingByVariantID,
            preferences: marketplacePreferences
        )
    }

    /// Live update from the shared preferences store (the view
    /// forwards every change): badges and prices re-gate at once.
    func updateMarketplacePreferences(_ preferences: MarketplacePreferences) {
        guard preferences != marketplacePreferences else { return }
        marketplacePreferences = preferences
    }

    /// Marketplace visibility for this watch's catalog.
    func selection(for item: PriceWatchItem) -> MarketplaceCatalogSelection {
        marketplacePreferences.selection(for: item.language)
    }

    func isEnabled(
        _ marketplace: MarketplaceSearch, for item: PriceWatchItem
    ) -> Bool {
        marketplacePreferences.isEnabled(marketplace, for: item.language)
    }

    /// Only a real (positive) cached price is a price: absent, zero or
    /// non-positive means "no price" and must never read as below any
    /// threshold. The evaluator already filters this way; the guard is
    /// repeated at this boundary so no caller can resurrect a 0,00 EUR.
    func cachedPriceEUR(for item: PriceWatchItem) -> Double? {
        // The cache is a Cardmarket price: hidden (nil) while
        // Cardmarket is disabled for this watch's catalog.
        guard isEnabled(.cardmarket, for: item),
              let price = evaluator.cachedPriceEUR(
            pricing: pricingByVariantID[item.variantID]
        ), price.isFinite, price > 0 else { return nil }
        return price
    }

    /// Catalog summary for artwork/set line and detail navigation.
    /// Nil when the exact `(variantID, language)` printing is not in
    /// the catalog (or no card repository was injected): the card then
    /// shows its placeholder and tapping edits the threshold instead
    /// of opening a detail that cannot load.
    func summary(for item: PriceWatchItem) -> CardSummary? {
        summariesByVariantID[item.variantID]
    }

    func cardTraderState(for item: PriceWatchItem) -> PriceWatchCardTraderState {
        guard isEnabled(.cardTrader, for: item) else { return .notChecked }
        switch cardTraderOutcomes[item.variantID] {
        case .quote(let quote)?:
            guard let price = quote.minimumZeroPriceEUR,
                  price.isFinite, price > 0 else { return .noZeroOffers }
            return .price(price)
        case .needsConfirmation?:
            return .needsConfirmation
        case .mappingNotFound?:
            return .mappingNotFound
        case .disabled?, .noToken?, nil:
            return .notChecked
        }
    }

    func isBelowThreshold(_ item: PriceWatchItem) -> Bool {
        alerts.contains { $0.item.variantID == item.variantID }
    }

    func cardTraderQuote(for item: PriceWatchItem) -> CardTraderQuote? {
        switch cardTraderOutcomes[item.variantID] {
        case .quote(let quote)?:
            return quote
        case .disabled?, .noToken?, .needsConfirmation?, .mappingNotFound?, nil:
            return nil
        }
    }

    func isCardTraderBelowThreshold(_ item: PriceWatchItem) -> Bool {
        guard isEnabled(.cardTrader, for: item),
              let price = cardTraderQuote(for: item)?.minimumZeroPriceEUR,
              price.isFinite, price > 0,
              item.thresholdEUR.isFinite, item.thresholdEUR > 0 else {
            return false
        }
        return price <= item.thresholdEUR
    }

    func cardTraderNeedsConfirmation(_ item: PriceWatchItem) -> Bool {
        guard isEnabled(.cardTrader, for: item) else { return false }
        switch cardTraderOutcomes[item.variantID] {
        case .needsConfirmation?:
            return true
        case .disabled?, .noToken?, .quote?, .mappingNotFound?, nil:
            return false
        }
    }

    func cardTraderMappingNotFound(_ item: PriceWatchItem) -> Bool {
        guard isEnabled(.cardTrader, for: item) else { return false }
        switch cardTraderOutcomes[item.variantID] {
        case .mappingNotFound?:
            return true
        case .disabled?, .noToken?, .quote?, .needsConfirmation?, nil:
            return false
        }
    }

    func confirmCardTraderMapping(
        candidate: CardTraderMappingCandidate,
        reference: CardTraderCardReference
    ) async {
        guard let cardTraderWorkspace,
              let item = items.first(where: { $0.variantID == reference.variantID }),
              isEnabled(.cardTrader, for: item) else { return }
        let service = CardTraderQuoteService(workspace: cardTraderWorkspace)
        service.confirmMapping(candidate: candidate, reference: reference)
        do {
            cardTraderOutcomes[reference.variantID] = try await service.outcome(
                for: reference, marketplacePreferences: marketplacePreferences
            )
            cardTraderErrorMessage = nil
        } catch let error as CardTraderError {
            cardTraderErrorMessage = L10n.CardTrader.errorText(error)
        } catch {
            logger?.warning("CardTrader confirm failed: \(type(of: error))")
            cardTraderErrorMessage = L10n.CardTrader.errorNetwork
        }
    }

    func load() async {
        defer { isLoading = false }
        do {
            items = try await repository.watchItems()
            errorMessage = nil
        } catch {
            logger?.error("Failed loading price watchlist: \(error)")
            errorMessage = L10n.PriceWatch.loadError
            return
        }
        await loadSummaries()
        await loadCachedPricing()
    }

    /// One batch lookup for exactly the watched IDs; the same ID can
    /// exist once per language, so a summary only counts when its
    /// language is the watched printing's language. Failure degrades
    /// to placeholder artwork, never to a blocked watchlist.
    private func loadSummaries() async {
        guard let cardRepository, !items.isEmpty else {
            summariesByVariantID = [:]
            return
        }
        do {
            let summaries = try await cardRepository.cardSummaries(
                variantIDs: items.map(\.variantID)
            )
            let byIdentity = Dictionary(
                summaries.map { ("\($0.id)|\($0.language.identifier)", $0) },
                uniquingKeysWith: { first, _ in first }
            )
            var matched: [String: CardSummary] = [:]
            for item in items {
                let key = "\(item.variantID)|\(item.language.identifier)"
                if let summary = byIdentity[key] {
                    matched[item.variantID] = summary
                }
            }
            summariesByVariantID = matched
        } catch {
            logger?.warning("Watchlist artwork lookup failed: \(error)")
            summariesByVariantID = [:]
        }
    }

    func setNotificationsEnabled(_ enabled: Bool) async {
        notificationsEnabled = await notificationService.setOptedIn(enabled)
    }

    func updateThreshold(_ thresholdEUR: Double, for item: PriceWatchItem) async {
        guard thresholdEUR.isFinite, thresholdEUR > 0 else {
            errorMessage = L10n.PriceWatch.invalidThreshold
            return
        }
        var updated = item
        updated.thresholdEUR = thresholdEUR
        updated.lastNotifiedPriceEUR = nil
        updated.lastNotifiedCardTraderPriceEUR = nil
        await persist(updated)
    }

    func remove(_ item: PriceWatchItem) async {
        do {
            try await repository.deleteWatchItem(variantID: item.variantID)
            items.removeAll { $0.variantID == item.variantID }
            summariesByVariantID[item.variantID] = nil
            pricingByVariantID[item.variantID] = nil
            cardTraderOutcomes[item.variantID] = nil
        } catch {
            logger?.error("Failed removing price watch: \(error)")
            errorMessage = L10n.PriceWatch.loadError
        }
    }

    /// User-started refresh through the existing provider, then alert
    /// evaluation + opt-in local notification for newly-below prices.
    func refreshPrices() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        // No Cardmarket refresh request for a watch whose catalog
        // has Cardmarket disabled (mirrors card detail).
        for item in items where item.hasStoredPricingSource
            && isEnabled(.cardmarket, for: item) {
            guard let pricingProvider else { break }
            do {
                if let pricing = try await pricingProvider.refreshPricing(
                    cardID: item.pricingRemoteID, language: item.language
                ) {
                    pricingByVariantID[item.variantID] = pricing
                }
            } catch {
                logger?.warning("Price refresh failed for \(item.variantID): \(error)")
            }
        }
        let notifiable = evaluator.notifiableAlerts(
            items: items, pricingByVariantID: pricingByVariantID,
            preferences: marketplacePreferences
        )
        let notifiedIDs = await notificationService.notify(alerts: notifiable)
        for alert in notifiable where notifiedIDs.contains(alert.item.variantID) {
            var updated = alert.item
            updated.lastNotifiedPriceEUR = alert.priceEUR
            await persist(updated)
        }
        await refreshCardTraderQuotes()
    }

    /// CardTrader Zero minima beside the Cardmarket cache, on the same
    /// explicit refresh. Disabled/no-token outcomes make no requests;
    /// ambiguous mappings stay visible for confirmation in the row.
    private func refreshCardTraderQuotes() async {
        guard let cardTraderWorkspace else { return }
        let service = CardTraderQuoteService(workspace: cardTraderWorkspace)
        guard service.isEnabled else {
            cardTraderOutcomes = [:]
            return
        }
        // No CardTrader request for a watch whose catalog has
        // CardTrader disabled; the rest get the Settings > Prezzi
        // condition/language filters, as in card detail.
        let enabledItems = items.filter { isEnabled(.cardTrader, for: $0) }
        guard !enabledItems.isEmpty else { return }
        cardTraderErrorMessage = nil
        var quotesByVariantID: [String: CardTraderQuote] = [:]
        for item in enabledItems {
            let reference = CardTraderCardReference(
                variantID: item.variantID, name: item.cardName,
                setCode: item.setCode, setAbbreviation: item.setCode,
                setName: nil, collectorNumber: item.collectorNumber
            )
            do {
                let outcome = try await service.outcome(
                    for: reference,
                    marketplacePreferences: marketplacePreferences
                )
                cardTraderOutcomes[item.variantID] = outcome
                if case .quote(let quote) = outcome {
                    quotesByVariantID[item.variantID] = quote
                }
            } catch let error as CardTraderError {
                cardTraderErrorMessage = L10n.CardTrader.errorText(error)
                logger?.warning("CardTrader watch refresh failed for \(item.variantID)")
            } catch {
                cardTraderErrorMessage = L10n.CardTrader.errorNetwork
                logger?.warning("CardTrader watch refresh failed for \(item.variantID)")
            }
        }
        let notifiable = cardTraderEvaluator.notifiableAlerts(
            items: items, quotesByVariantID: quotesByVariantID,
            preferences: marketplacePreferences
        )
        let notifiedIDs = await notificationService.notify(
            cardTraderAlerts: notifiable
        )
        for alert in notifiable where notifiedIDs.contains(alert.item.variantID) {
            var updated = alert.item
            updated.lastNotifiedCardTraderPriceEUR = alert.priceEUR
            await persist(updated)
        }
    }

    private func loadCachedPricing() async {
        guard let pricingProvider else { return }
        for item in items where item.hasStoredPricingSource {
            do {
                if let pricing = try await pricingProvider.cachedPricing(
                    cardID: item.pricingRemoteID, language: item.language
                ) {
                    pricingByVariantID[item.variantID] = pricing
                }
            } catch {
                logger?.warning("Cached pricing unavailable for \(item.variantID): \(error)")
            }
        }
    }

    private func persist(_ item: PriceWatchItem) async {
        do {
            try await repository.save(item)
            items.removeAll { $0.variantID == item.variantID }
            items.append(item)
            items.sort { $0.cardName.lowercased() < $1.cardName.lowercased() }
            errorMessage = nil
        } catch {
            logger?.error("Failed saving price watch: \(error)")
            errorMessage = L10n.PriceWatch.loadError
        }
    }
}
