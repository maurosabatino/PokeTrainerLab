import Foundation

/// Persistence for the player's personal league/tournament calendar.
/// Local to the device: events are not part of backup or iCloud sync.
public protocol PersonalEventRepository: Sendable {
    func events() async throws -> [PersonalEvent]
    func save(_ event: PersonalEvent) async throws
    func delete(id: PersonalEvent.ID) async throws
}

/// Applies the reminder plan for personal events. Authorization is asked
/// only when the player opts a reminder in; `reschedule` replaces exactly
/// the personal-event pending notifications with the current plan.
public protocol EventReminderScheduler: Sendable {
    /// Requests notification authorization; returns whether it is granted.
    func requestAuthorization() async -> Bool
    func reschedule(events: [PersonalEvent], now: Date) async
}
