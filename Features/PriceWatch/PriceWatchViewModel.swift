import Foundation
import Observation
import PokeTrainerLabDomain

/// Watchlist state. Prices are read from the existing pricing cache;
/// `refreshPrices()` reuses the existing TCGDex provider per watched card
/// (the same route Card Detail uses) and only then evaluates alerts and
/// optional local notifications. No new network source, no scraping.
@Observable
@MainActor
final class PriceWatchViewModel {
    private(set) var items: [PriceWatchItem] = []
    private(set) var pricingByVariantID: [String: CardPricing] = [:]
    private(set) var errorMessage: String?
    private(set) var isRefreshing = false
    private(set) var notificationsEnabled = false
    /// CardTrader Zero outcomes per watched card, filled on the same
    /// user-started refresh as the Cardmarket cache. Empty (and no
    /// network) while CardTrader is off or has no token.
    private(set) var cardTraderOutcomes: [String: CardTraderQuoteOutcome] = [:]
    private(set) var cardTraderErrorMessage: String?

    private let repository: PriceWatchRepository
    private let pricingProvider: (any CardPricingProvider)?
    private let cardTraderWorkspace: CardTraderWorkspace?
    private let cardTraderEvaluator = EvaluateCardTraderWatchUseCase()
    private let notificationService: PriceWatchNotificationService
    private let evaluator = EvaluatePriceWatchUseCase()
    private let logger: AppLogger?

    init(
        repository: PriceWatchRepository,
        pricingProvider: (any CardPricingProvider)? = nil,
        cardTraderWorkspace: CardTraderWorkspace? = nil,
        notificationService: PriceWatchNotificationService = PriceWatchNotificationService(),
        logger: AppLogger? = nil
    ) {
        self.repository = repository
        self.pricingProvider = pricingProvider
        self.cardTraderWorkspace = cardTraderWorkspace
        self.notificationService = notificationService
        self.logger = logger
        notificationsEnabled = notificationService.isOptedIn
    }

    var alerts: [PriceWatchAlert] {
        evaluator.execute(items: items, pricingByVariantID: pricingByVariantID)
    }

    func cachedPriceEUR(for item: PriceWatchItem) -> Double? {
        evaluator.cachedPriceEUR(pricing: pricingByVariantID[item.variantID])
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
        guard let price = cardTraderQuote(for: item)?.minimumZeroPriceEUR else {
            return false
        }
        return price <= item.thresholdEUR
    }

    func cardTraderNeedsConfirmation(_ item: PriceWatchItem) -> Bool {
        switch cardTraderOutcomes[item.variantID] {
        case .needsConfirmation?:
            return true
        case .disabled?, .noToken?, .quote?, .mappingNotFound?, nil:
            return false
        }
    }

    func cardTraderMappingNotFound(_ item: PriceWatchItem) -> Bool {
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
        guard let cardTraderWorkspace else { return }
        let service = CardTraderQuoteService(workspace: cardTraderWorkspace)
        service.confirmMapping(candidate: candidate, reference: reference)
        do {
            cardTraderOutcomes[reference.variantID] = try await service.outcome(
                for: reference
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
        do {
            items = try await repository.watchItems()
            errorMessage = nil
        } catch {
            logger?.error("Failed loading price watchlist: \(error)")
            errorMessage = L10n.PriceWatch.loadError
            return
        }
        await loadCachedPricing()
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
        for item in items where item.hasStoredPricingSource {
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
        let notifiable = evaluator.notifiableAlerts(items: items, pricingByVariantID: pricingByVariantID)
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
        cardTraderErrorMessage = nil
        var quotesByVariantID: [String: CardTraderQuote] = [:]
        for item in items {
            let reference = CardTraderCardReference(
                variantID: item.variantID, name: item.cardName,
                setCode: item.setCode, setAbbreviation: item.setCode,
                setName: nil, collectorNumber: item.collectorNumber
            )
            do {
                let outcome = try await service.outcome(for: reference)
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
            items: items, quotesByVariantID: quotesByVariantID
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
