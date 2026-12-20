import Foundation
import PokeTrainerLabDomain
import UserNotifications

/// Local (never remote) price-watch alerts, strictly opt-in.
/// Authorization is requested only when the user enables the toggle.
/// Alerts are evaluated by the caller after a price refresh (or a cached
/// load) and delivered immediately; nothing polls in the background and
/// no price is fetched by this service.
final class PriceWatchNotificationService: @unchecked Sendable {
    static let optInDefaultsKey = "notifications.priceWatch.optIn.v1"

    private let defaults: UserDefaults
    private let center: UNUserNotificationCenter

    init(defaults: UserDefaults = .standard, center: UNUserNotificationCenter = .current()) {
        self.defaults = defaults
        self.center = center
    }

    var isOptedIn: Bool {
        defaults.bool(forKey: Self.optInDefaultsKey)
    }

    /// Returns the effective opt-in state after authorization.
    func setOptedIn(_ enabled: Bool) async -> Bool {
        guard enabled else {
            defaults.set(false, forKey: Self.optInDefaultsKey)
            return false
        }
        let granted = (try? await center.requestAuthorization(options: [.alert, .badge])) ?? false
        defaults.set(granted, forKey: Self.optInDefaultsKey)
        return granted
    }

    /// CardTrader Zero variant of `notify(alerts:)`: same opt-in, same
    /// immediate local delivery, body declares the API cache window.
    /// Returns the variant ids actually notified.
    func notify(cardTraderAlerts: [CardTraderWatchAlert]) async -> [String] {
        guard isOptedIn, !cardTraderAlerts.isEmpty else { return [] }
        var notified: [String] = []
        // Last line of defence: never notify a zero/non-positive
        // "price", however the alert was constructed.
        for alert in cardTraderAlerts
        where alert.priceEUR.isFinite && alert.priceEUR > 0 {
            let content = UNMutableNotificationContent()
            content.title = L10n.PriceWatch.notificationTitle
            let price = alert.priceEUR.formatted(.currency(code: "EUR"))
            let threshold = alert.item.thresholdEUR.formatted(.currency(code: "EUR"))
            content.body = L10n.CardTrader.watchNotificationBody(
                cardName: alert.item.cardName, price: price, threshold: threshold
            )
            let request = UNNotificationRequest(
                identifier: "priceWatch.cardTrader.\(alert.item.variantID)",
                content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
            )
            do {
                try await center.add(request)
                notified.append(alert.item.variantID)
            } catch {
                continue
            }
        }
        return notified
    }

    /// Posts one local notification per alert. Returns the variant ids
    /// actually notified so the caller can persist `lastNotifiedPriceEUR`.
    func notify(alerts: [PriceWatchAlert]) async -> [String] {
        guard isOptedIn, !alerts.isEmpty else { return [] }
        var notified: [String] = []
        for alert in alerts where alert.priceEUR.isFinite && alert.priceEUR > 0 {
            let content = UNMutableNotificationContent()
            content.title = L10n.PriceWatch.notificationTitle
            let price = alert.priceEUR.formatted(.currency(code: "EUR"))
            let threshold = alert.item.thresholdEUR.formatted(.currency(code: "EUR"))
            content.body = L10n.PriceWatch.notificationBody(
                cardName: alert.item.cardName, price: price, threshold: threshold
            )
            let request = UNNotificationRequest(
                identifier: "priceWatch.\(alert.item.variantID)",
                content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
            )
            do {
                try await center.add(request)
                notified.append(alert.item.variantID)
            } catch {
                continue
            }
        }
        return notified
    }
}
