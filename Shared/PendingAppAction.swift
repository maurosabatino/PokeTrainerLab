import Foundation

/// Action requested from outside the app UI (Siri / Shortcuts App
/// Intents), handed to the app through the App Group so the intent never
/// touches repositories itself. The app consumes it once on becoming
/// active and asks the user to confirm anything that writes data
/// (recording a match), so a shortcut can never silently save to the
/// wrong deck.
struct PendingAppAction: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        case openDeck
        case recordMatch
    }

    let kind: Kind
    let deckName: String?
    let opponentArchetype: String?
    /// MatchOutcome raw value (`win`/`loss`/`tie`), when recording.
    let outcome: String?
    let createdAt: Date

    /// Stale actions (app not opened for a day) are dropped, not replayed.
    func isFresh(now: Date) -> Bool {
        now.timeIntervalSince(createdAt) >= 0
            && now.timeIntervalSince(createdAt) < 24 * 60 * 60
    }
}

struct PendingAppActionStore: Sendable {
    static let defaultsKey = "pendingAppAction.v1"

    private let defaults: UserDefaults?

    init(defaults: UserDefaults? = UserDefaults(suiteName: WidgetSnapshotStore.appGroupIdentifier)) {
        self.defaults = defaults
    }

    func save(_ action: PendingAppAction) {
        guard let defaults, let data = try? JSONEncoder().encode(action) else { return }
        defaults.set(data, forKey: Self.defaultsKey)
    }

    /// Reads and clears the pending action (consume-once).
    func consume(now: Date = Date()) -> PendingAppAction? {
        guard let defaults, let data = defaults.data(forKey: Self.defaultsKey) else {
            return nil
        }
        defaults.removeObject(forKey: Self.defaultsKey)
        guard let action = try? JSONDecoder().decode(PendingAppAction.self, from: data),
              action.isFresh(now: now)
        else { return nil }
        return action
    }
}
