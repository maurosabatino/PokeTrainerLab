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
        static let zeroNeedsConfirmation = String(
            localized: "prices.watch.zero_needs_confirmation"
        )
        static let zeroNoOffers = String(localized: "prices.watch.zero_no_offers")
        static let zeroNotFound = String(localized: "prices.watch.zero_not_found")
        static let confirmPrinting = String(
            localized: "prices.watch.confirm_printing"
        )
        /// Source hidden by the marketplace preferences for this
        /// catalog: declared, never a stale price or a dash.
        static let zeroHidden = String(
            localized: "prices.watch.zero_hidden"
        )
        static let cacheHidden = String(
            localized: "prices.watch.cache_hidden"
        )

        /// Short card lines: the watch card shows Zero, cache and
        /// threshold as three essential rows, so each label stays one
        /// word and the amount is never the part that truncates.
        static func cachePrice(_ price: String) -> String {
            String(format: String(localized: "prices.watch.cache_price"), price)
        }

        static func thresholdValue(_ threshold: String) -> String {
            String(
                format: String(localized: "prices.watch.threshold_value"),
                threshold
            )
        }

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
