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
        static let copyDeckPTCGL = String(localized: "decks.competition.copy_deck_ptcgl")
        static let copyDeckLimitless = String(localized: "decks.competition.copy_deck_limitless")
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

        static let variants = String(localized: "decks.competition.variants")
        static let variant = String(localized: "decks.competition.variant")
        static let variantName = String(localized: "decks.competition.variant_name")
        static let currentVariant = String(localized: "decks.competition.current_variant")
        static let archivedVariant = String(localized: "decks.competition.archived_variant")
        static let variantProposalExplanation = String(localized: "decks.competition.variant_proposal_explanation")
        static let createVariant = String(localized: "decks.competition.create_variant")
        static let renameVariant = String(localized: "decks.competition.rename_variant")
        static let archiveVariant = String(localized: "decks.competition.archive_variant")
        static let unarchiveVariant = String(localized: "decks.competition.unarchive_variant")
        static let deleteVariantTitle = String(localized: "decks.competition.delete_variant_title")
        static let smallSample = String(localized: "decks.competition.small_sample")
        static let firstSecond = String(localized: "decks.competition.first_second")
        static let goingFirst = String(localized: "decks.competition.going_first")
        static let goingSecond = String(localized: "decks.competition.going_second")
        static let wentFirstTitle = String(localized: "decks.competition.went_first_title")
        static let wentFirstUnknown = String(localized: "decks.competition.went_first_unknown")
        static let deckAndGlobal = String(localized: "decks.competition.deck_and_global")
        static let globalStatistics = String(localized: "decks.competition.global_statistics")

        static func variantMatches(_ count: Int) -> String {
            String(format: String(localized: "decks.competition.variant_matches"), count)
        }

        static func variantDiff(_ parentName: String, _ diff: String) -> String {
            String(format: String(localized: "decks.competition.variant_diff"), parentName, diff)
        }

        static func variantProposal(_ suggestedName: String) -> String {
            String(format: String(localized: "decks.competition.variant_proposal"), suggestedName)
        }

        static func newVariantOption(_ suggestedName: String) -> String {
            String(format: String(localized: "decks.competition.new_variant_option"), suggestedName)
        }

        static func deleteVariantMessage(_ matchCount: Int) -> String {
            String(format: String(localized: "decks.competition.delete_variant_message"), matchCount)
        }

        static func wilsonInterval(_ count: Int, _ lower: String, _ upper: String) -> String {
            String(format: String(localized: "decks.competition.wilson_interval"), count, lower, upper)
        }

        static let compareTitle = String(localized: "decks.competition.compare_title")
        static let compareA = String(localized: "decks.competition.compare_a")
        static let compareB = String(localized: "decks.competition.compare_b")
        static let compareDiffTitle = String(localized: "decks.competition.compare_diff_title")
        static let compareNoDiff = String(localized: "decks.competition.compare_no_diff")
        static let compareDisclaimer = String(localized: "decks.competition.compare_disclaimer")
        static let compareOverlap = String(localized: "decks.competition.compare_overlap")
        static let compareNoOverlap = String(localized: "decks.competition.compare_no_overlap")
        static let exportTitle = String(localized: "decks.competition.export_title")
        static let exportCSV = String(localized: "decks.competition.export_csv")
        static let exportPDF = String(localized: "decks.competition.export_pdf")
        static let exportFooter = String(localized: "decks.competition.export_footer")

        static func compareDelta(_ delta: String) -> String {
            String(format: String(localized: "decks.competition.compare_delta"), delta)
        }

        static let consistencyTitle = String(localized: "decks.competition.consistency_title")
        static let consistencyExplanation = String(localized: "decks.competition.consistency_explanation")
        static let mulliganRate = String(localized: "decks.competition.mulligan_rate")
        static let benchSetupRate = String(localized: "decks.competition.bench_setup_rate")
        static let loneActiveRate = String(localized: "decks.competition.lone_active_rate")
        static let averageBench = String(localized: "decks.competition.average_bench")
        static let firstPrizeRate = String(localized: "decks.competition.first_prize_rate")
        static let averageFirstPrizeTurn = String(localized: "decks.competition.average_first_prize_turn")
        static let averagePrizesTaken = String(localized: "decks.competition.average_prizes_taken")
        static let averagePrizesConceded = String(localized: "decks.competition.average_prizes_conceded")
        static let averageTurns = String(localized: "decks.competition.average_turns")
        static let setupActive = String(localized: "decks.competition.setup_active")
        static let setupBench = String(localized: "decks.competition.setup_bench")
        static let setupMulligans = String(localized: "decks.competition.setup_mulligans")
        static let previewTitle = String(localized: "decks.competition.preview_title")
        static let previewExplanation = String(localized: "decks.competition.preview_explanation")
        static let previewPrizes = String(localized: "decks.competition.preview_prizes")
        static let previewPrizesTaken = String(localized: "decks.competition.preview_prizes_taken")
        static let previewTruncated = String(localized: "decks.competition.preview_truncated")
        static let previewDuplicate = String(localized: "decks.competition.preview_duplicate")
        static let previewSaveAnyway = String(localized: "decks.competition.preview_save_anyway")
        static let previewApply = String(localized: "decks.competition.preview_apply")
        static let previewUnknownPlayer = String(localized: "decks.competition.preview_unknown_player")

        static func consistencyAnalyzed(_ analyzed: Int, _ excluded: Int) -> String {
            String(format: String(localized: "decks.competition.consistency_analyzed"), analyzed, excluded)
        }

        static func rateWithCount(_ rate: String, _ numerator: Int, _ denominator: Int) -> String {
            String(format: String(localized: "decks.competition.rate_with_count"), rate, numerator, denominator)
        }

        static func metricWithCount(_ value: String, _ count: Int) -> String {
            String(format: String(localized: "decks.competition.metric_with_count"), value, count)
        }

        static func openingActive(_ pokemon: String) -> String {
            String(format: String(localized: "decks.competition.opening_active"), pokemon)
        }

        static func previewPlayers(_ user: String, _ opponent: String) -> String {
            String(format: String(localized: "decks.competition.preview_players"), user, opponent)
        }

        static func previewUnrecognized(_ count: Int) -> String {
            String(format: String(localized: "decks.competition.preview_unrecognized"), count)
        }

        static func previewVariantProposal(_ name: String) -> String {
            String(format: String(localized: "decks.competition.preview_variant_proposal"), name)
        }

        static func record(_ stats: MatchStatistics) -> String {
            String(
                format: String(localized: "decks.competition.record"),
                stats.wins, stats.losses, stats.ties
            )
        }
        enum Coaching {
            static let sectionTitle = String(localized: "decks.competition.coaching.section_title")
            static let open = String(localized: "decks.competition.coaching.open")
            static let hintDisabled = String(localized: "decks.competition.coaching.hint_disabled")
            static let title = String(localized: "decks.competition.coaching.title")
            static let intro = String(localized: "decks.competition.coaching.intro")
            static let includeMeta = String(localized: "decks.competition.coaching.include_meta")
            static let prepare = String(localized: "decks.competition.coaching.prepare")
            static let preparing = String(localized: "decks.competition.coaching.preparing")
            static let previewTitle = String(localized: "decks.competition.coaching.preview_title")
            static let previewMessage = String(localized: "decks.competition.coaching.preview_message")
            static let send = String(localized: "decks.competition.coaching.send")
            static let sending = String(localized: "decks.competition.coaching.sending")
            static let resultTitle = String(localized: "decks.competition.coaching.result_title")
            static let disclaimer = String(localized: "decks.competition.coaching.disclaimer")
            static let noData = String(localized: "decks.competition.coaching.no_data")
            static let metaFailed = String(localized: "decks.competition.coaching.meta_failed")
            static let cancel = String(localized: "decks.competition.coaching.cancel")
        }

    }
}
