import Foundation

/// Pure reminder planning for personal events: which local notifications
/// should exist right now. The notification service applies the plan; this
/// use case only decides, so it is testable without UserNotifications.
public struct PlanEventRemindersUseCase: Sendable {
    public struct Input: Sendable {
        public let events: [PersonalEvent]
        public let now: Date

        public init(events: [PersonalEvent], now: Date) {
            self.events = events
            self.now = now
        }
    }

    /// One reminder to schedule, as typed data.
    public struct ReminderPlan: Sendable, Hashable {
        public let eventID: PersonalEvent.ID
        public let identifier: String
        public let fireDate: Date

        public init(eventID: PersonalEvent.ID, identifier: String, fireDate: Date) {
            self.eventID = eventID
            self.identifier = identifier
            self.fireDate = fireDate
        }
    }

    /// Prefix of every personal-event notification identifier, so the
    /// service can replace exactly its own pending requests.
    public static let identifierPrefix = "personal-event."

    public init() {}

    public static func identifier(for eventID: PersonalEvent.ID) -> String {
        identifierPrefix + eventID.uuidString
    }

    /// Reminders for future events whose opt-in lead time has not passed
    /// yet, soonest first. Past events and `none` lead times plan nothing.
    public func execute(_ input: Input) -> [ReminderPlan] {
        input.events
            .compactMap { event -> ReminderPlan? in
                guard event.startsAt > input.now,
                      let fireDate = event.reminderDate,
                      fireDate > input.now else { return nil }
                return ReminderPlan(
                    eventID: event.id,
                    identifier: Self.identifier(for: event.id),
                    fireDate: fireDate
                )
            }
            .sorted { ($0.fireDate, $0.identifier) < ($1.fireDate, $1.identifier) }
    }

    /// The next upcoming event, for Home and the widget. Ties break by
    /// title so the choice is deterministic.
    public func nextEvent(events: [PersonalEvent], now: Date) -> PersonalEvent? {
        events
            .filter { $0.startsAt > now }
            .sorted { ($0.startsAt, $0.title) < ($1.startsAt, $1.title) }
            .first
    }
}
