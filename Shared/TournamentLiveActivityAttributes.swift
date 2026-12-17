import ActivityKit
import Foundation

/// Live Activity for a tournament/league in progress, started explicitly
/// by the player from the personal calendar. Attributes are the static
/// event identity; state is the mutable record/phase. Compiled into both
/// the app (starts/updates/ends) and the widget extension (renders).
struct TournamentLiveActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable, Sendable {
        var deckName: String?
        var wins: Int
        var losses: Int
        var ties: Int
        var phase: String

        var recordText: String { "\(wins)–\(losses)–\(ties)" }
    }

    let eventTitle: String
    let startsAt: Date
}
