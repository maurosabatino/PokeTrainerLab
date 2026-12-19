import Foundation

extension L10n {
    enum PriceWatch {
        static let title = String(localized: "prices.watch.title")
        static let subtitle = String(localized: "prices.watch.subtitle")
        static let empty = String(localized: "prices.watch.empty")
        static let threshold = String(localized: "prices.watch.threshold")
        static let setThreshold = String(localized: "prices.watch.set_threshold")
        static let noCachedPrice = String(localized: "prices.watch.no_cached_price")
        static let belowThreshold = String(localized: "prices.watch.below_threshold")
        static let scope = String(localized: "prices.watch.scope")
        static let refresh = String(localized: "prices.watch.refresh")
        static let notifications = String(localized: "prices.watch.notifications")
        static let notificationsHint = String(localized: "prices.watch.notifications_hint")
        static let notificationTitle = String(localized: "prices.watch.notification_title")
        static let remove = String(localized: "prices.watch.remove")
        static let saved = String(localized: "prices.watch.saved")
        static let invalidThreshold = String(localized: "prices.watch.invalid_threshold")
        static let loadError = String(localized: "prices.watch.load_error")
        static let updateThreshold = String(localized: "prices.watch.update_threshold")

        static func existing(threshold: String) -> String {
            String(format: String(localized: "prices.watch.existing"), threshold)
        }

        static func cachedPrice(_ price: String) -> String {
            String(format: String(localized: "prices.watch.cached_price"), price)
        }

        static func notificationBody(cardName: String, price: String, threshold: String) -> String {
            String(
                format: String(localized: "prices.watch.notification_body"),
                cardName, price, threshold
            )
        }
    }
}
