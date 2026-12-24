import Foundation
import PokeTrainerLabDomain
import UserNotifications

/// Local (never remote) rotation reminders, strictly opt-in.
///
/// Authorization is requested only when the user turns the toggle on.
/// The plan comes from `RotationNotificationPlanner`: no announced
/// rotation date exists in the model, so the reminder is a weekly
/// re-planned nudge while rotating-soon cards sit in the user's decks,
/// not a claim about when rotation happens.
final class RotationNotificationService: @unchecked Sendable {
    static let optInDefaultsKey = "notifications.rotation.optIn.v1"

    private let defaults: UserDefaults
    private let center: UNUserNotificationCenter
    private let planner = RotationNotificationPlanner()

    init(
        defaults: UserDefaults = .standard,
        center: UNUserNotificationCenter = .current()
    ) {
        self.defaults = defaults
        self.center = center
    }

    var isOptedIn: Bool {
        defaults.bool(forKey: Self.optInDefaultsKey)
    }

    /// Returns the effective opt-in state after authorization: if the user
    /// denies notifications at the system prompt, the toggle stays off.
    func setOptedIn(_ enabled: Bool) async -> Bool {
        guard enabled else {
            defaults.set(false, forKey: Self.optInDefaultsKey)
            center.removePendingNotificationRequests(
                withIdentifiers: [RotationNotificationPlanner.identifier]
            )
            return false
        }
        let granted = (try? await center.requestAuthorization(options: [.alert, .badge])) ?? false
        defaults.set(granted, forKey: Self.optInDefaultsKey)
        return granted
    }

    func refresh(rotatingCardCount: Int, affectedDeckCount: Int, now: Date = Date()) async {
        let plan = planner.plan(
            RotationNotificationPlanner.Input(
                isOptedIn: isOptedIn,
                rotatingCardCount: rotatingCardCount,
                affectedDeckCount: affectedDeckCount,
                now: now
            )
        )
        center.removePendingNotificationRequests(
            withIdentifiers: [RotationNotificationPlanner.identifier]
        )
        guard let plan else { return }
        let content = UNMutableNotificationContent()
        content.title = L10n.Settings.Notifications.rotationTitle
        content.body = L10n.Settings.Notifications.rotationBody(
            cards: plan.rotatingCardCount,
            decks: plan.affectedDeckCount
        )
        let interval = max(60, plan.fireDate.timeIntervalSince(now))
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(
            identifier: plan.identifier,
            content: content,
            trigger: trigger
        )
        try? await center.add(request)
    }
}
