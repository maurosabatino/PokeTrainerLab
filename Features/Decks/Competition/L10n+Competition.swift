import Foundation
import PokeTrainerLabDomain

extension L10n.Decks {
    enum Competition {
        static let addMatch = String(localized: "decks.competition.add_match")
        static let addMatchup = String(localized: "decks.competition.add_matchup")
        static let assessmentTitle = String(localized: "decks.competition.assessment_title")
        static let byArchetype = String(localized: "decks.competition.by_archetype")
        static let byEvent = String(localized: "decks.competition.by_event")
        static let date = String(localized: "decks.competition.date")
        static let delete = String(localized: "decks.competition.delete")
        static let emptyMatches = String(localized: "decks.competition.empty_matches")
        static let event = String(localized: "decks.competition.event")
        static let format = String(localized: "decks.competition.format")
        static let history = String(localized: "decks.competition.history")
        static let loadError = String(localized: "decks.competition.load_error")
        static let matchTitle = String(localized: "decks.competition.match_title")
        static let matrix = String(localized: "decks.competition.matrix")
        static let opponent = String(localized: "decks.competition.opponent")
        static let outcomeTitle = String(localized: "decks.competition.outcome_title")
        static let rateExplanation = String(localized: "decks.competition.rate_explanation")
        static let rotationExplanation = String(localized: "decks.competition.rotation_explanation")
        static let rotationRisk = String(localized: "decks.competition.rotation_risk")
        static let statistics = String(localized: "decks.competition.statistics")
        static let title = String(localized: "decks.competition.title")
        static let writeError = String(localized: "decks.competition.write_error")

        static let battleLog = String(localized: "decks.competition.battle_log")
        static let battleSetup = String(localized: "decks.competition.battle_setup")
        static let reviewBattleLog = String(localized: "decks.competition.review_battle_log")
        static let removeBattleLog = String(localized: "decks.competition.remove_battle_log")
        static let unrecognizedBattleLog = String(localized: "decks.competition.unrecognized_battle_log")
        static let recordedTurns = String(localized: "decks.competition.recorded_turns")
        static let firstPrize = String(localized: "decks.competition.first_prize")
        static let month = String(localized: "decks.competition.month")
        static let playerHistory = String(localized: "decks.competition.player_history")
        static let copyDeck = String(localized: "decks.competition.copy_deck")
        static let shareDeck = String(localized: "decks.competition.share_deck")

        static func battleTurn(_ number: Int, player: String) -> String {
            String(format: String(localized: "decks.competition.battle_turn"), number, player)
        }

        static func outcome(_ outcome: MatchOutcome) -> String {
            switch outcome {
            case .win: String(localized: "decks.competition.win")
            case .loss: String(localized: "decks.competition.loss")
            case .tie: String(localized: "decks.competition.tie")
            }
        }

        static func assessment(_ assessment: MatchupAssessment) -> String {
            switch assessment {
            case .autoloss: String(localized: "decks.competition.autoloss")
            case .unfavored: String(localized: "decks.competition.unfavored")
            case .even: String(localized: "decks.competition.even")
            case .favored: String(localized: "decks.competition.favored")
            case .autowin: String(localized: "decks.competition.autowin")
            }
        }

        static func record(_ stats: MatchStatistics) -> String {
            String(
                format: String(localized: "decks.competition.record"),
                stats.wins, stats.losses, stats.ties
            )
        }
    }
}
