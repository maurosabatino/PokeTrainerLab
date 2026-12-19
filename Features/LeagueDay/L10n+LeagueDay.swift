import Foundation
import PokeTrainerLabDomain

extension L10n {
    /// League day (v1.3): tournament mode, Championship Points, loans.
    enum LeagueDay {
        static let title = String(localized: "league_day.title")
        static let subtitle = String(localized: "league_day.subtitle")
        static let loadError = String(localized: "league_day.load_error")
        static let saveError = String(localized: "league_day.save_error")
        static let activeExists = String(localized: "league_day.active_exists")
        static let variantUnavailable = String(localized: "league_day.variant_unavailable")
        static let matchSyncFailed = String(localized: "league_day.match_sync_failed")
        static let localOnlyFooter = String(localized: "league_day.local_only_footer")
        static let save = String(localized: "league_day.save")
        static let delete = String(localized: "league_day.delete")
        static let edit = String(localized: "league_day.edit")

        // Tournament mode
        static let startDay = String(localized: "league_day.start_day")
        static let startHint = String(localized: "league_day.start_hint")
        static let eventTitle = String(localized: "league_day.event_title")
        static let fromCalendar = String(localized: "league_day.from_calendar")
        static let noEvent = String(localized: "league_day.no_event")
        static let deck = String(localized: "league_day.deck")
        static let variant = String(localized: "league_day.variant")
        static let variantCurrent = String(localized: "league_day.variant_current")
        static let variantLocked = String(localized: "league_day.variant_locked")
        static let variantLockHint = String(localized: "league_day.variant_lock_hint")
        static let format = String(localized: "league_day.format")
        static let noDecks = String(localized: "league_day.no_decks")
        static let activeDay = String(localized: "league_day.active_day")
        static let pastDays = String(localized: "league_day.past_days")
        static let noPastDays = String(localized: "league_day.no_past_days")
        static let summary = String(localized: "league_day.summary")
        static let record = String(localized: "league_day.record")
        static let standingsPoints = String(localized: "league_day.standings_points")
        static let matchups = String(localized: "league_day.matchups")
        static let finishDay = String(localized: "league_day.finish_day")
        static let reopenDay = String(localized: "league_day.reopen_day")
        static let finalPlacement = String(localized: "league_day.final_placement")
        static let placementOptional = String(localized: "league_day.placement_optional")
        static let deleteDay = String(localized: "league_day.delete_day")
        static let deleteDayHint = String(localized: "league_day.delete_day_hint")

        // Rounds
        static let rounds = String(localized: "league_day.rounds")
        static let addRound = String(localized: "league_day.add_round")
        static let table = String(localized: "league_day.table")
        static let opponent = String(localized: "league_day.opponent")
        static let opponentArchetype = String(localized: "league_day.opponent_archetype")
        static let result = String(localized: "league_day.result")
        static let pending = String(localized: "league_day.pending")
        static let wentFirst = String(localized: "league_day.went_first")
        static let wentSecond = String(localized: "league_day.went_second")
        static let unknown = String(localized: "league_day.unknown")
        static let notes = String(localized: "league_day.notes")
        static let noRounds = String(localized: "league_day.no_rounds")
        static let deleteRound = String(localized: "league_day.delete_round")

        static func round(_ number: Int) -> String {
            String(format: String(localized: "league_day.round"), Int64(number))
        }

        static func points(_ count: Int) -> String {
            String(format: String(localized: "league_day.points"), Int64(count))
        }

        static func outcomeShort(_ outcome: MatchOutcome) -> String {
            switch outcome {
            case .win: String(localized: "league_day.win_short")
            case .loss: String(localized: "league_day.loss_short")
            case .tie: String(localized: "league_day.tie_short")
            }
        }

        static func outcome(_ outcome: MatchOutcome) -> String {
            switch outcome {
            case .win: String(localized: "league_day.win")
            case .loss: String(localized: "league_day.loss")
            case .tie: String(localized: "league_day.tie")
            }
        }

        // Championship Points
        static let championshipPoints = String(localized: "league_day.cp_title")
        static let championshipHint = String(localized: "league_day.cp_hint")
        static let addChampionshipPoints = String(localized: "league_day.cp_add")
        static let season = String(localized: "league_day.cp_season")
        static let seasonPlaceholder = String(localized: "league_day.cp_season_placeholder")
        static let eventType = String(localized: "league_day.cp_event_type")
        static let eventName = String(localized: "league_day.cp_event_name")
        static let eventDate = String(localized: "league_day.cp_event_date")
        static let placement = String(localized: "league_day.cp_placement")
        static let pointsLabel = String(localized: "league_day.cp_points")
        static let seasonTotal = String(localized: "league_day.cp_season_total")
        static let noChampionshipPoints = String(localized: "league_day.cp_empty")
        static let addToRegister = String(localized: "league_day.cp_add_to_register")
        static let championshipHistory = String(localized: "league_day.cp_history")

        static func championshipEventType(_ type: ChampionshipEventType) -> String {
            switch type {
            case .leagueChallenge: String(localized: "league_day.cp_type_challenge")
            case .leagueCup: String(localized: "league_day.cp_type_cup")
            case .regional: String(localized: "league_day.cp_type_regional")
            case .specialEvent: String(localized: "league_day.cp_type_special")
            case .international: String(localized: "league_day.cp_type_international")
            case .worlds: String(localized: "league_day.cp_type_worlds")
            case .other: String(localized: "league_day.cp_type_other")
            }
        }

        static func seasonSummary(points: Int, events: Int) -> String {
            String(
                format: String(localized: "league_day.cp_season_summary"),
                Int64(points), Int64(events)
            )
        }

        // Loans
        static let loans = String(localized: "league_day.loans_title")
        static let loansHint = String(localized: "league_day.loans_hint")
        static let addLoan = String(localized: "league_day.loan_add")
        static let lentOut = String(localized: "league_day.loan_lent_out")
        static let borrowedIn = String(localized: "league_day.loan_borrowed_in")
        static let direction = String(localized: "league_day.loan_direction")
        static let card = String(localized: "league_day.loan_card")
        static let searchCard = String(localized: "league_day.loan_search_card")
        static let quantity = String(localized: "league_day.loan_quantity")
        static let counterpartyOut = String(localized: "league_day.loan_counterparty_out")
        static let counterpartyIn = String(localized: "league_day.loan_counterparty_in")
        static let purpose = String(localized: "league_day.loan_purpose")
        static let lentAt = String(localized: "league_day.loan_lent_at")
        static let expectedReturn = String(localized: "league_day.loan_expected_return")
        static let hasExpectedReturn = String(localized: "league_day.loan_has_expected_return")
        static let returnChecklist = String(localized: "league_day.loan_checklist")
        static let returned = String(localized: "league_day.loan_returned")
        static let overdue = String(localized: "league_day.loan_overdue")
        static let noLoans = String(localized: "league_day.loan_empty")
        static let markReturned = String(localized: "league_day.loan_mark_returned")
        static let markOutstanding = String(localized: "league_day.loan_mark_outstanding")
        static let returnedCopies = String(localized: "league_day.loan_returned_copies")

        static func loanDirection(_ direction: CardLoanDirection) -> String {
            switch direction {
            case .lentOut: lentOut
            case .borrowedIn: borrowedIn
            }
        }

        static func outstandingCopies(_ count: Int, of total: Int) -> String {
            String(
                format: String(localized: "league_day.loan_outstanding_copies"),
                Int64(count), Int64(total)
            )
        }
    }
}
