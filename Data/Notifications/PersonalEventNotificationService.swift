import Foundation
import PokeTrainerLabDomain
import UserNotifications

/// Local (never remote) reminders for personal league/tournament events,
/// strictly opt-in per event. Authorization is requested only when the
/// player picks a reminder lead time; rescheduling replaces exactly this
/// feature's pending requests (identifier prefix from the planner).
final class PersonalEventNotificationService: EventReminderScheduler, @unchecked Sendable {
    private let center: UNUserNotificationCenter
    private let planner = PlanEventRemindersUseCase()

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .badge, .sound])) ?? false
    }

    func reschedule(events: [PersonalEvent], now: Date) async {
        let pending = await center.pendingNotificationRequests()
        let staleIdentifiers = pending
            .map(\.identifier)
            .filter { $0.hasPrefix(PlanEventRemindersUseCase.identifierPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: staleIdentifiers)

        // Duplicate event ids in the local store must not trap
        // rescheduling: first entry wins.
        let eventsByID = Dictionary(
            events.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        for plan in planner.execute(.init(events: events, now: now)) {
            guard let event = eventsByID[plan.eventID] else { continue }
            let content = UNMutableNotificationContent()
            content.title = event.title
            content.body = L10n.Calendar.reminderBody(event.startsAt)
            content.sound = .default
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
}
