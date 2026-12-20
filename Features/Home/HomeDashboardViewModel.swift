import Foundation
import Observation
import PokeTrainerLabDomain

/// Secondary Home B data (events, matches, watchlist alerts), loaded
/// from the repositories the composition root already injects through
/// the environment. Each source fails independently: a broken source
/// marks its section unavailable instead of emptying the dashboard or
/// pretending there is nothing to show.
@Observable
@MainActor
final class HomeDashboardViewModel {
    /// Typed load request, mirroring `HomeCompetitionOverviewViewModel`:
    /// dependencies arrive as data from the view's environment.
    struct LoadRequest {
        let personalEventRepository: PersonalEventRepository?
        let matchRepository: (any MatchRecordRepository)?
        let priceWatchRepository: (any PriceWatchRepository)?
        let pricingProvider: (any CardPricingProvider)?
        let logger: AppLogger?
        /// Cardmarket-disabled catalogs never alert on Home either.
        var marketplacePreferences: MarketplacePreferences = .default
    }

    private(set) var summary = HomeDashboardSummary.empty
    private(set) var isLoading = false
    private(set) var eventsUnavailable = false
    private(set) var matchesUnavailable = false
    private(set) var watchlistUnavailable = false

    private let watchEvaluator = EvaluatePriceWatchUseCase()

    func load(_ request: LoadRequest, now: Date = Date()) async {
        isLoading = true
        defer { isLoading = false }

        let events = await loadEvents(request)
        let matches = await loadMatches(request)
        let watch = await loadWatchlist(request)
        guard !Task.isCancelled else { return }
        summary = HomeDashboardBuilder.build(HomeDashboardInput(
            events: events,
            matches: matches,
            watchAlerts: watch.alerts,
            watchlistCount: watch.count,
            watchlistChecked: watch.checked,
            now: now
        ))
    }

    private func loadEvents(_ request: LoadRequest) async -> [PersonalEvent] {
        guard let repository = request.personalEventRepository else {
            eventsUnavailable = true
            return []
        }
        do {
            let events = try await repository.events()
            eventsUnavailable = false
            return events
        } catch is CancellationError {
            return []
        } catch {
            request.logger?.warning("Home events load failed: \(error)")
            eventsUnavailable = true
            return []
        }
    }

    private func loadMatches(_ request: LoadRequest) async -> [MatchRecord] {
        guard let repository = request.matchRepository else {
            matchesUnavailable = true
            return []
        }
        do {
            let matches = try await repository.matches()
            matchesUnavailable = false
            return matches
        } catch is CancellationError {
            return []
        } catch {
            request.logger?.warning("Home matches load failed: \(error)")
            matchesUnavailable = true
            return []
        }
    }

    private struct WatchlistResult {
        var alerts: [PriceWatchAlert] = []
        var count = 0
        var checked = false
    }

    /// Watchlist alerts from cached Cardmarket prices only, exactly as
    /// the profile dashboard does: opening Home never triggers a price
    /// refresh or any network call. `checked` stays false unless every
    /// watched card had a cached price to compare against.
    private func loadWatchlist(_ request: LoadRequest) async -> WatchlistResult {
        guard let repository = request.priceWatchRepository else {
            watchlistUnavailable = true
            return WatchlistResult()
        }
        let items: [PriceWatchItem]
        do {
            items = try await repository.watchItems()
            watchlistUnavailable = false
        } catch is CancellationError {
            return WatchlistResult()
        } catch {
            request.logger?.warning("Home watchlist load failed: \(error)")
            watchlistUnavailable = true
            return WatchlistResult()
        }
        var result = WatchlistResult(count: items.count)
        guard let pricingProvider = request.pricingProvider else { return result }
        var pricingByVariantID: [String: CardPricing] = [:]
        for item in items where item.hasStoredPricingSource {
            do {
                if let pricing = try await pricingProvider.cachedPricing(
                    cardID: item.pricingRemoteID, language: item.language
                ) {
                    pricingByVariantID[item.variantID] = pricing
                }
            } catch is CancellationError {
                return result
            } catch {
                request.logger?.warning("Home cached pricing load failed: \(error)")
                return result
            }
        }
        result.alerts = watchEvaluator.execute(
            items: items, pricingByVariantID: pricingByVariantID,
            preferences: request.marketplacePreferences
        )
        let eligibleItems = items.filter {
            request.marketplacePreferences
                .isEnabled(.cardmarket, for: $0.language)
        }
        let pricedCount = eligibleItems.filter {
            watchEvaluator.cachedPriceEUR(
                pricing: pricingByVariantID[$0.variantID]
            ) != nil
        }.count
        result.checked = pricedCount == eligibleItems.count
        return result
    }
}
