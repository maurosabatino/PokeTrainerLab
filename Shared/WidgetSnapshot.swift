import Foundation

/// Data the Home Screen widget can show, written by the app into the shared
/// App Group and read by the widget extension. Every field is optional:
/// the widget renders only what really exists and never invents a deck,
/// a record or a league date.
struct WidgetSnapshot: Codable, Equatable, Sendable {
    static let currentVersion = 1

    let version: Int
    let deckName: String?
    let wins: Int?
    let losses: Int?
    let ties: Int?
    /// Next league/event, only when the player recorded a future personal
    /// event (or a future-dated match with an event name); `nil` otherwise.
    let nextLeagueName: String?
    let nextLeagueDate: Date?
    let generatedAt: Date

    init(
        deckName: String?,
        wins: Int?,
        losses: Int?,
        ties: Int?,
        nextLeagueName: String?,
        nextLeagueDate: Date?,
        generatedAt: Date
    ) {
        version = Self.currentVersion
        self.deckName = deckName
        self.wins = wins
        self.losses = losses
        self.ties = ties
        self.nextLeagueName = nextLeagueName
        self.nextLeagueDate = nextLeagueDate
        self.generatedAt = generatedAt
    }

    var hasRecord: Bool {
        guard let wins, let losses, let ties else { return false }
        return wins > 0 || losses > 0 || ties > 0
    }

    var hasLeague: Bool { nextLeagueName != nil && nextLeagueDate != nil }

    /// Copy with the league cleared, used for the timeline entry that
    /// starts when the event does, so a stale league never lingers.
    func clearingLeague() -> WidgetSnapshot {
        WidgetSnapshot(
            deckName: deckName, wins: wins, losses: losses, ties: ties,
            nextLeagueName: nil, nextLeagueDate: nil, generatedAt: generatedAt
        )
    }

    var recordText: String? {
        guard hasRecord, let wins, let losses, let ties else { return nil }
        return "\(wins)–\(losses)–\(ties)"
    }
}

/// One future event candidate for the widget, as typed data (no closures).
struct WidgetLeagueCandidate: Equatable, Sendable {
    let name: String
    let date: Date
}

/// Pure selection rules for the widget snapshot, kept testable without
/// WidgetKit, repositories or the clock.
enum WidgetSnapshotBuilder {
    struct Input: Sendable {
        let deckName: String?
        let wins: Int?
        let losses: Int?
        let ties: Int?
        let leagueCandidates: [WidgetLeagueCandidate]
        let now: Date
    }

    static func build(_ input: Input) -> WidgetSnapshot {
        let nextLeague = input.leagueCandidates
            .filter { $0.date > input.now && !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
            .sorted { ($0.date, $0.name) < ($1.date, $1.name) }
            .first
        let deckName = input.deckName?.trimmingCharacters(in: .whitespacesAndNewlines)
        return WidgetSnapshot(
            deckName: deckName?.isEmpty == true ? nil : deckName,
            wins: input.wins.map { max(0, $0) },
            losses: input.losses.map { max(0, $0) },
            ties: input.ties.map { max(0, $0) },
            nextLeagueName: nextLeague?.name,
            nextLeagueDate: nextLeague?.date,
            generatedAt: input.now
        )
    }
}


/// Pure timeline planning for the widget, testable without WidgetKit:
/// the current snapshot, plus (when a future league exists) an entry at
/// the league start with the league cleared. Refresh is requested at the
/// league start or after one hour, whichever comes first.
enum WidgetTimelinePlanner {
    struct Entry: Equatable, Sendable {
        let date: Date
        let snapshot: WidgetSnapshot?
    }

    struct Plan: Equatable, Sendable {
        let entries: [Entry]
        let refreshAfter: Date
    }

    static func plan(snapshot: WidgetSnapshot?, now: Date) -> Plan {
        let hourlyRefresh = now.addingTimeInterval(3_600)
        guard let snapshot, let leagueDate = snapshot.nextLeagueDate, leagueDate > now else {
            // A league already in the past is stale data, not content.
            let cleaned = snapshot?.hasLeague == true ? snapshot?.clearingLeague() : snapshot
            return Plan(entries: [Entry(date: now, snapshot: cleaned)], refreshAfter: hourlyRefresh)
        }
        return Plan(
            entries: [
                Entry(date: now, snapshot: snapshot),
                Entry(date: leagueDate, snapshot: snapshot.clearingLeague())
            ],
            refreshAfter: min(hourlyRefresh, leagueDate)
        )
    }
}
