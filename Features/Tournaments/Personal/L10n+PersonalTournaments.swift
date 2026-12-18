import Foundation

extension L10n {
    enum PersonalTournaments {
        static let title = String(localized: "tournaments.personal.title")
        static let subtitle = String(localized: "tournaments.personal.subtitle")
        static let new = String(localized: "tournaments.personal.new")
        static let namePlaceholder = String(localized: "tournaments.personal.name_placeholder")
        static let empty = String(localized: "tournaments.personal.empty")
        static let players = String(localized: "tournaments.personal.players")
        static let addPlayer = String(localized: "tournaments.personal.add_player")
        static let playerPlaceholder = String(localized: "tournaments.personal.player_placeholder")
        static let rounds = String(localized: "tournaments.personal.rounds")
        static let addResult = String(localized: "tournaments.personal.add_result")
        static let playerA = String(localized: "tournaments.personal.player_a")
        static let playerB = String(localized: "tournaments.personal.player_b")
        static let outcome = String(localized: "tournaments.personal.outcome")
        static let aWins = String(localized: "tournaments.personal.a_wins")
        static let bWins = String(localized: "tournaments.personal.b_wins")
        static let draw = String(localized: "tournaments.personal.draw")
        static let bye = String(localized: "tournaments.personal.bye")
        static let standings = String(localized: "tournaments.personal.standings")
        static let tiebreakers = String(localized: "tournaments.personal.tiebreakers")
        static let needPlayers = String(localized: "tournaments.personal.need_players")
        static let samePlayer = String(localized: "tournaments.personal.same_player")
        static let delete = String(localized: "tournaments.personal.delete")
        static let loadError = String(localized: "tournaments.personal.load_error")
        static let saveError = String(localized: "tournaments.personal.save_error")

        static func round(_ number: Int) -> String {
            String(format: String(localized: "tournaments.personal.round"), Int64(number))
        }

        static func points(_ count: Int) -> String {
            String(format: String(localized: "tournaments.personal.points"), Int64(count))
        }

        static func record(wins: Int, draws: Int, losses: Int) -> String {
            String(
                format: String(localized: "tournaments.personal.record"),
                Int64(wins), Int64(draws), Int64(losses)
            )
        }
    }
}
