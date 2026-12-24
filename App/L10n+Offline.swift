import Foundation

extension L10n {
    enum Offline {
        static let title = String(localized: "offline.title")
        static let preparing = String(localized: "offline.preparing")
        static let start = String(localized: "offline.start")
        static let pause = String(localized: "offline.pause")
        static let resume = String(localized: "offline.resume")
        static let images = String(localized: "offline.images")
        static let branding = String(localized: "offline.branding")
        static let cacheBranding = String(localized: "offline.cacheBranding")
        static let cacheCardImages = String(localized: "offline.cacheCardImages")
        static let cardImagesNote = String(localized: "offline.cardImagesNote")

        static func optedInSets(_ count: Int) -> String {
            String(format: String(localized: "offline.optedInSets"), Int64(count))
        }
        static let information = String(localized: "offline.information")
        static let waiting = String(localized: "offline.waiting")
        static let complete = String(localized: "offline.complete")
        static let scheduledFallback = String(localized: "offline.scheduledFallback")
        static let retryMessage = String(localized: "offline.retryMessage")
        static let description = String(localized: "offline.description")
        static let legacyDescription = String(localized: "offline.legacyDescription")
    }
}
