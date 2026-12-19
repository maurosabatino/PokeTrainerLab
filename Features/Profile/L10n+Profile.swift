import Foundation

extension L10n {
    enum Profile {
        static let title = String(localized: "profile.title")
        static let trainer = String(localized: "profile.trainer")
        static let openProfile = String(localized: "profile.open")
        static let settingsCTA = String(localized: "profile.settings_cta")
        static let matches = String(localized: "profile.matches")
        static let wins = String(localized: "profile.wins")
        static let winRate = String(localized: "profile.win_rate")
        static let activeDecks = String(localized: "profile.active_decks")
        static let collection = String(localized: "profile.collection")
        static let completion = String(localized: "profile.completion")
        static let missingCards = String(localized: "profile.missing_cards")
        static let missingHint = String(localized: "profile.missing_hint")
        static let watchlist = String(localized: "profile.watchlist")
        static let belowThreshold = String(localized: "profile.below_threshold")
        static let nextLeague = String(localized: "profile.next_league")
        static let noUpcomingEvent = String(localized: "profile.no_upcoming_event")
        static let estimatedValue = String(localized: "profile.estimated_value")
        static let cachedPricesHint = String(localized: "profile.cached_prices_hint")
        static let systemStatus = String(localized: "profile.system_status")
        static let sync = String(localized: "profile.system.sync")
        static let syncDone = String(localized: "profile.system.sync_done")
        static let syncPending = String(localized: "profile.system.sync_pending")
        static let backup = String(localized: "profile.system.backup")
        static let backupAvailable = String(localized: "profile.system.backup_available")
        static let cardTrader = String(localized: "profile.system.cardtrader")
        static let gemini = String(localized: "profile.system.gemini")
        static let connected = String(localized: "profile.system.connected")
        static let enabledNoKey = String(localized: "profile.system.enabled_no_key")
        static let off = String(localized: "profile.system.off")
        static let imageCache = String(localized: "profile.system.image_cache")
        static let loadError = String(localized: "profile.load_error")
        static let record = String(localized: "profile.record")

        static func ownedOfTotal(owned: Int, total: Int) -> String {
            String(format: String(localized: "profile.owned_of_total"), owned, total)
        }

        static func pricedCopies(priced: Int, total: Int) -> String {
            String(format: String(localized: "profile.priced_copies"), priced, total)
        }
    }
}
