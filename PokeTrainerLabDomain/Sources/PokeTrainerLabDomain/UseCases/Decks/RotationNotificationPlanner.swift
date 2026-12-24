import Foundation

/// A planned local rotation notification. `identifier` is stable for the
/// same risk picture so re-planning replaces instead of stacking alerts.
public struct RotationNotificationPlan: Sendable, Hashable {
    public let identifier: String
    public let rotatingCardCount: Int
    public let affectedDeckCount: Int
    public let fireDate: Date

    public init(
        identifier: String,
        rotatingCardCount: Int,
        affectedDeckCount: Int,
        fireDate: Date
    ) {
        self.identifier = identifier
        self.rotatingCardCount = rotatingCardCount
        self.affectedDeckCount = affectedDeckCount
        self.fireDate = fireDate
    }
}

/// Pure planning for opt-in local rotation notifications.
///
/// The app knows which regulation mark rotates next, but no announced
/// rotation *date* exists in the model, so the plan never claims one:
/// when opted in and rotating-soon cards are in the user's decks, one
/// reminder is scheduled a week out (re-planned on each app evaluation,
/// same identifier). Opted out or no risk means no plan, and the caller
/// cancels any pending reminder.
public struct RotationNotificationPlanner: Sendable {
    public static let identifier = "rotation.reminder"

    public init() {}

    public struct Input: Sendable {
        public let isOptedIn: Bool
        public let rotatingCardCount: Int
        public let affectedDeckCount: Int
        public let now: Date

        public init(
            isOptedIn: Bool,
            rotatingCardCount: Int,
            affectedDeckCount: Int,
            now: Date
        ) {
            self.isOptedIn = isOptedIn
            self.rotatingCardCount = rotatingCardCount
            self.affectedDeckCount = affectedDeckCount
            self.now = now
        }
    }

    public func plan(_ input: Input) -> RotationNotificationPlan? {
        guard input.isOptedIn, input.rotatingCardCount > 0, input.affectedDeckCount > 0 else {
            return nil
        }
        return RotationNotificationPlan(
            identifier: Self.identifier,
            rotatingCardCount: input.rotatingCardCount,
            affectedDeckCount: input.affectedDeckCount,
            fireDate: input.now.addingTimeInterval(7 * 24 * 60 * 60)
        )
    }
}
