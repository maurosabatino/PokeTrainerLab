import Foundation
import PokeTrainerLabDomain

extension L10n.Decks.Competition {
    /// v1.2 Testing lab strings (gauntlet, diff vs meta, AI game review).
    enum Testing {
        static let sectionTitle = String(localized: "decks.competition.testing.section_title")
        static let open = String(localized: "decks.competition.testing.open")
        static let title = String(localized: "decks.competition.testing.title")
        static let intro = String(localized: "decks.competition.testing.intro")
        static let deckScope = String(localized: "decks.competition.testing.deck_scope")
        static let cancel = String(localized: "decks.competition.testing.cancel")
        static let save = String(localized: "decks.competition.testing.save")

        static func variantScope(_ name: String) -> String {
            String(format: String(localized: "decks.competition.testing.variant_scope"), name)
        }

        enum Gauntlet {
            static let title = String(localized: "decks.competition.testing.gauntlet.title")
            static let intro = String(localized: "decks.competition.testing.gauntlet.intro")
            static let empty = String(localized: "decks.competition.testing.gauntlet.empty")
            static let add = String(localized: "decks.competition.testing.gauntlet.add")
            static let archetypeName = String(localized: "decks.competition.testing.gauntlet.archetype_name")
            static let targetGames = String(localized: "decks.competition.testing.gauntlet.target_games")
            static let covered = String(localized: "decks.competition.testing.gauntlet.covered")
            static let priorityNext = String(localized: "decks.competition.testing.gauntlet.priority_next")
            static let sourceMeta = String(localized: "decks.competition.testing.gauntlet.source_meta")
            static let sourceManual = String(localized: "decks.competition.testing.gauntlet.source_manual")
            static let recordWin = String(localized: "decks.competition.testing.gauntlet.record_win")
            static let recordLoss = String(localized: "decks.competition.testing.gauntlet.record_loss")
            static let recordTie = String(localized: "decks.competition.testing.gauntlet.record_tie")
            static let increaseTarget = String(localized: "decks.competition.testing.gauntlet.increase_target")
            static let decreaseTarget = String(localized: "decks.competition.testing.gauntlet.decrease_target")
            static let delete = String(localized: "decks.competition.testing.gauntlet.delete")
            static let seedFromMeta = String(localized: "decks.competition.testing.gauntlet.seed_from_meta")
            static let seedHint = String(localized: "decks.competition.testing.gauntlet.seed_hint")

            static func coverage(_ played: Int, _ target: Int) -> String {
                String(
                    format: String(localized: "decks.competition.testing.gauntlet.coverage"),
                    played, target
                )
            }

            static func remaining(_ count: Int) -> String {
                String(format: String(localized: "decks.competition.testing.gauntlet.remaining"), count)
            }

            static func metaShare(_ share: String) -> String {
                String(format: String(localized: "decks.competition.testing.gauntlet.meta_share"), share)
            }

            static func seeded(_ count: Int) -> String {
                String(format: String(localized: "decks.competition.testing.gauntlet.seeded"), count)
            }
        }

        enum Meta {
            static let title = String(localized: "decks.competition.testing.meta.title")
            static let intro = String(localized: "decks.competition.testing.meta.intro")
            static let load = String(localized: "decks.competition.testing.meta.load")
            static let loading = String(localized: "decks.competition.testing.meta.loading")
            static let failed = String(localized: "decks.competition.testing.meta.failed")
            static let unavailable = String(localized: "decks.competition.testing.meta.unavailable")
            static let chooseArchetype = String(localized: "decks.competition.testing.meta.choose_archetype")
            static let smallSample = String(localized: "decks.competition.testing.meta.small_sample")
            static let descriptiveNote = String(localized: "decks.competition.testing.meta.descriptive_note")
            static let fieldOnly = String(localized: "decks.competition.testing.meta.field_only")
            static let variantOnly = String(localized: "decks.competition.testing.meta.variant_only")
            static let shared = String(localized: "decks.competition.testing.meta.shared")
            static let noLists = String(localized: "decks.competition.testing.meta.no_lists")
            static let sampleTitle = String(localized: "decks.competition.testing.meta.sample_title")

            static func sampleFormat(_ format: String) -> String {
                String(format: String(localized: "decks.competition.testing.meta.sample_format"), format)
            }

            static func sampleWindow(_ start: String, _ end: String) -> String {
                String(
                    format: String(localized: "decks.competition.testing.meta.sample_window"),
                    start, end
                )
            }

            static func sampleEvents(_ count: Int) -> String {
                String(format: String(localized: "decks.competition.testing.meta.sample_events"), count)
            }

            static func samplePlayers(_ count: Int) -> String {
                String(format: String(localized: "decks.competition.testing.meta.sample_players"), count)
            }

            static func sampleLists(_ count: Int) -> String {
                String(format: String(localized: "decks.competition.testing.meta.sample_lists"), count)
            }

            static func excludedLists(_ count: Int) -> String {
                String(format: String(localized: "decks.competition.testing.meta.excluded_lists"), count)
            }

            static func inclusion(_ rate: String, _ including: Int, _ sample: Int) -> String {
                String(
                    format: String(localized: "decks.competition.testing.meta.inclusion"),
                    rate, including, sample
                )
            }

            static func variantCopies(_ count: Int) -> String {
                String(format: String(localized: "decks.competition.testing.meta.variant_copies"), count)
            }

            static func fieldCopies(_ min: Int, _ max: Int, _ average: String) -> String {
                String(
                    format: String(localized: "decks.competition.testing.meta.field_copies"),
                    min, max, average
                )
            }
        }

        enum Review {
            static let title = String(localized: "decks.competition.testing.review.title")
            static let intro = String(localized: "decks.competition.testing.review.intro")
            static let empty = String(localized: "decks.competition.testing.review.empty")
            static let hintDisabled = String(localized: "decks.competition.testing.review.hint_disabled")
            static let prepare = String(localized: "decks.competition.testing.review.prepare")
            static let preparing = String(localized: "decks.competition.testing.review.preparing")
            static let previewTitle = String(localized: "decks.competition.testing.review.preview_title")
            static let previewMessage = String(localized: "decks.competition.testing.review.preview_message")
            static let send = String(localized: "decks.competition.testing.review.send")
            static let sending = String(localized: "decks.competition.testing.review.sending")
            static let resultTitle = String(localized: "decks.competition.testing.review.result_title")
            static let facts = String(localized: "decks.competition.testing.review.facts")
            static let inferences = String(localized: "decks.competition.testing.review.inferences")
            static let testNext = String(localized: "decks.competition.testing.review.test_next")
            static let disclaimer = String(localized: "decks.competition.testing.review.disclaimer")
            static let unrecognized = String(localized: "decks.competition.testing.review.unrecognized")
            static let save = String(localized: "decks.competition.testing.review.save")
            static let saved = String(localized: "decks.competition.testing.review.saved")
            static let deleteSaved = String(localized: "decks.competition.testing.review.delete_saved")
            static let savedTitle = String(localized: "decks.competition.testing.review.saved_title")
        }
    }
}
