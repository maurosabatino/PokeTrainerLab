import Foundation
import Observation
import PokeTrainerLabDomain

/// Dependencies for the profile dashboard, grouped as typed data so the
/// view model initializer stays readable as sections are added.
struct ProfileDependencies {
    var userProfileRepository: any UserProfileRepository
    var dashboardData: any HomeDashboardDataProviding
    var deckRepository: DeckRepository
    var matchRepository: (any MatchRecordRepository)?
    var cardRepository: CardRepository
    var cardSetRepository: (any CardSetRepository)? = nil
    var cardOwnershipRepository: CardOwnershipRepository
    var cardPricingRepository: CardPricingRepository
    var priceWatchRepository: any PriceWatchRepository
    var pricingProvider: (any CardPricingProvider)?
    var personalEventRepository: PersonalEventRepository
    var systemStatus: ProfileSystemStatus
    var logger: AppLogger?
    /// Read at each load, so a marketplace toggled in Settings
    /// (inside the profile sheet) re-gates the count on return.
    var marketplacePreferencesRepository:
        (any MarketplacePreferencesRepository)?
}

@Observable
@MainActor
final class ProfileViewModel {
    private(set) var profile: UserProfile
    private(set) var dashboard = ProfileDashboard.empty
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    let systemStatus: ProfileSystemStatus

    private let dependencies: ProfileDependencies
    private let watchEvaluator = EvaluatePriceWatchUseCase()

    init(dependencies: ProfileDependencies) {
        self.dependencies = dependencies
        systemStatus = dependencies.systemStatus
        profile = dependencies.userProfileRepository.load()
    }

    var displayName: String {
        profile.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func load(now: Date = Date()) async {
        isLoading = true
        defer { isLoading = false }
        profile = dependencies.userProfileRepository.load()
        do {
            async let aggregatesTask = dependencies.dashboardData.aggregates(
                language: profile.cardLanguage
            )
            async let decksTask = dependencies.deckRepository.decks()
            async let ownershipsTask = dependencies.cardOwnershipRepository.ownerships()
            async let pricingTask = dependencies.cardPricingRepository.pricing(
                language: profile.cardLanguage
            )
            async let eventsTask = dependencies.personalEventRepository.events()
            let aggregates = try await aggregatesTask
            let decks = try await decksTask
            let ownerships = try await ownershipsTask
            let pricing = try await pricingTask
            let events = try await eventsTask
            let matches = try await loadMatches()
            let watch = await loadWatchlist()
            dashboard = ProfileDashboardBuilder.build(ProfileDashboardInput(
                decks: decks,
                matches: matches,
                ownedPrintings: aggregates.ownedCards,
                totalPrintings: aggregates.totalCards,
                ownedCopiesByDeckLimitID: aggregates.ownedCopiesByDeckLimitID,
                watchlistCount: watch.count,
                watchlistBelowThreshold: watch.belowThreshold,
                events: events,
                ownerships: ownerships,
                pricing: pricing,
                now: now
            ))
            errorMessage = nil
        } catch {
            dependencies.logger?.error("Profile dashboard load failed: \(error)")
            errorMessage = L10n.Profile.loadError
        }
    }

    private func loadMatches() async throws -> [MatchRecord] {
        guard let matchRepository = dependencies.matchRepository else { return [] }
        return try await matchRepository.matches()
    }

    /// Watchlist alerts from cached Cardmarket prices only: opening the
    /// profile never triggers a price refresh or network call.
    private func loadWatchlist() async -> (count: Int, belowThreshold: Int) {
        do {
            let items = try await dependencies.priceWatchRepository.watchItems()
            guard let pricingProvider = dependencies.pricingProvider else {
                return (items.count, 0)
            }
            var pricingByVariantID: [String: CardPricing] = [:]
            for item in items where item.hasStoredPricingSource {
                if let pricing = try await pricingProvider.cachedPricing(
                    cardID: item.pricingRemoteID, language: item.language
                ) {
                    pricingByVariantID[item.variantID] = pricing
                }
            }
            let alerts = watchEvaluator.execute(
                items: items, pricingByVariantID: pricingByVariantID,
                preferences: dependencies.marketplacePreferencesRepository?
                    .load() ?? .default
            )
            return (items.count, alerts.count)
        } catch {
            dependencies.logger?.warning("Profile watchlist load failed: \(error)")
            return (0, 0)
        }
    }
}
