import Foundation

/// What a personal calendar entry is: a league night, a tournament the
/// player plans to attend, or anything else around the game.
public enum PersonalEventKind: String, Sendable, Hashable, Codable, CaseIterable {
    case league
    case tournament
    case other
}

/// Opt-in local reminder lead time for a personal event. `none` is the
/// default: nothing is scheduled and no notification permission is asked
/// until the player picks a lead time.
public enum EventReminderLeadTime: String, Sendable, Hashable, Codable, CaseIterable {
    case none
    case oneHour
    case oneDay
    case oneWeek

    public var interval: TimeInterval? {
        switch self {
        case .none: nil
        case .oneHour: 60 * 60
        case .oneDay: 24 * 60 * 60
        case .oneWeek: 7 * 24 * 60 * 60
        }
    }
}

/// One personal league/tournament entry, created by the player. Stored
/// locally on the device; the app never invents events or dates.
public struct PersonalEvent: Sendable, Hashable, Identifiable, Codable {
    public let id: UUID
    public var title: String
    public var kind: PersonalEventKind
    public var startsAt: Date
    public var location: String?
    public var notes: String?
    /// Deck the player plans to bring, when chosen.
    public var deckID: Deck.ID?
    public var reminderLeadTime: EventReminderLeadTime
    public let createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        kind: PersonalEventKind = .league,
        startsAt: Date,
        location: String? = nil,
        notes: String? = nil,
        deckID: Deck.ID? = nil,
        reminderLeadTime: EventReminderLeadTime = .none,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.kind = kind
        self.startsAt = startsAt
        self.location = location
        self.notes = notes
        self.deckID = deckID
        self.reminderLeadTime = reminderLeadTime
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public func isUpcoming(now: Date) -> Bool { startsAt > now }

    /// When the reminder should fire, or `nil` without an opt-in lead time.
    public var reminderDate: Date? {
        reminderLeadTime.interval.map { startsAt.addingTimeInterval(-$0) }
    }
}
