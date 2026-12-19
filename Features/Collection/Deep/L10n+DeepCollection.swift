import Foundation
import PokeTrainerLabDomain

extension L10n {
    enum Deep {
        static let title = String(localized: "deep.title")
        static let entry = String(localized: "deep.entry")
        static let subtitle = String(localized: "deep.subtitle")
        static let limitsNote = String(localized: "deep.limits_note")
        static let loadError = String(localized: "deep.load_error")
        static let saveError = String(localized: "deep.save_error")
        static let unavailable = String(localized: "deep.unavailable")

        enum Locations {
            static let title = String(localized: "deep.locations.title")
            static let empty = String(localized: "deep.locations.empty")
            static let add = String(localized: "deep.locations.add")
            static let name = String(localized: "deep.locations.name")
            static let kind = String(localized: "deep.locations.kind")
            static let note = String(localized: "deep.locations.note")
            static let archive = String(localized: "deep.locations.archive")
            static let archived = String(localized: "deep.locations.archived")
            static let unassigned = String(localized: "deep.locations.unassigned")
            static let position = String(localized: "deep.locations.position")
            static let positionHint = String(localized: "deep.locations.position_hint")
            static let assign = String(localized: "deep.locations.assign")
            static let move = String(localized: "deep.locations.move")
            static let unassign = String(localized: "deep.locations.unassign")
            static let whereIsIt = String(localized: "deep.locations.where")
            static let overAssigned = String(localized: "deep.locations.over_assigned")

            static func copies(_ count: Int) -> String {
                String(format: String(localized: "deep.locations.copies"), Int64(count))
            }

            static func unassignedCopies(_ count: Int) -> String {
                String(
                    format: String(localized: "deep.locations.unassigned_copies"),
                    Int64(count)
                )
            }

            static func kindLabel(_ kind: StorageLocationKind) -> String {
                switch kind {
                case .binder: String(localized: "deep.locations.kind.binder")
                case .box: String(localized: "deep.locations.kind.box")
                case .deckBox: String(localized: "deep.locations.kind.deck_box")
                case .other: String(localized: "deep.locations.kind.other")
                }
            }
        }

        enum Pull {
            static let title = String(localized: "deep.pull.title")
            static let chooseDeck = String(localized: "deep.pull.choose_deck")
            static let noDecks = String(localized: "deep.pull.no_decks")
            static let pullList = String(localized: "deep.pull.pull_list")
            static let returnList = String(localized: "deep.pull.return_list")
            static let missing = String(localized: "deep.pull.missing")
            static let complete = String(localized: "deep.pull.complete")

            static func summary(allocated: Int, needed: Int) -> String {
                String(
                    format: String(localized: "deep.pull.summary"),
                    Int64(allocated), Int64(needed)
                )
            }
        }

        enum Ledger {
            static let title = String(localized: "deep.ledger.title")
            static let empty = String(localized: "deep.ledger.empty")
            static let add = String(localized: "deep.ledger.add")
            static let appendOnlyNote = String(localized: "deep.ledger.append_only")
            static let quantity = String(localized: "deep.ledger.quantity")
            static let unitPrice = String(localized: "deep.ledger.unit_price")
            static let counterparty = String(localized: "deep.ledger.counterparty")
            static let source = String(localized: "deep.ledger.source")
            static let date = String(localized: "deep.ledger.date")
            static let card = String(localized: "deep.ledger.card")
            static let kind = String(localized: "deep.ledger.kind")
            static let reverse = String(localized: "deep.ledger.reverse")
            static let reconcile = String(localized: "deep.ledger.reconcile")
            static let reconciled = String(localized: "deep.ledger.reconciled")
            static let alignAll = String(localized: "deep.ledger.align_all")
            static let insufficient = String(localized: "deep.ledger.insufficient")

            static func discrepancy(owned: Int, ledger: Int) -> String {
                String(
                    format: String(localized: "deep.ledger.discrepancy"),
                    Int64(owned), Int64(ledger)
                )
            }

            static func kindLabel(_ kind: LedgerEntryKind) -> String {
                switch kind {
                case .purchase: String(localized: "deep.ledger.kind.purchase")
                case .sale: String(localized: "deep.ledger.kind.sale")
                case .tradeIn: String(localized: "deep.ledger.kind.trade_in")
                case .tradeOut: String(localized: "deep.ledger.kind.trade_out")
                case .giftIn: String(localized: "deep.ledger.kind.gift_in")
                case .giftOut: String(localized: "deep.ledger.kind.gift_out")
                case .productPull: String(localized: "deep.ledger.kind.product_pull")
                case .correction: String(localized: "deep.ledger.kind.correction")
                }
            }
        }

        enum Prices {
            static let title = String(localized: "deep.prices.title")
            static let history = String(localized: "deep.prices.history")
            static let empty = String(localized: "deep.prices.empty")
            static let capture = String(localized: "deep.prices.capture")
            static let captureNote = String(localized: "deep.prices.capture_note")
            static let cardTraderCacheNote = String(localized: "deep.prices.cardtrader_cache")

            static func coverage(priced: Int, total: Int) -> String {
                String(
                    format: String(localized: "deep.prices.coverage"),
                    Int64(priced), Int64(total)
                )
            }

            static func captured(_ count: Int) -> String {
                String(format: String(localized: "deep.prices.captured"), Int64(count))
            }

            static func sourceLabel(_ source: PriceSnapshotSource) -> String {
                switch source {
                case .tcgdexCardmarket: String(localized: "deep.prices.source.cardmarket")
                case .tcgdexTCGplayer: String(localized: "deep.prices.source.tcgplayer")
                case .cardTraderZero: String(localized: "deep.prices.source.cardtrader")
                }
            }
        }

        enum Sweep {
            static let title = String(localized: "deep.sweep.title")
            static let entry = String(localized: "deep.sweep.entry")
            static let start = String(localized: "deep.sweep.start")
            static let resume = String(localized: "deep.sweep.resume")
            static let queue = String(localized: "deep.sweep.queue")
            static let queueEmpty = String(localized: "deep.sweep.queue_empty")
            static let addToQueue = String(localized: "deep.sweep.add_queue")
            static let confirm = String(localized: "deep.sweep.confirm")
            static let reject = String(localized: "deep.sweep.reject")
            static let duplicate = String(localized: "deep.sweep.duplicate")
            static let undoLast = String(localized: "deep.sweep.undo_last")
            static let apply = String(localized: "deep.sweep.apply")
            static let undoBatch = String(localized: "deep.sweep.undo_batch")
            static let discard = String(localized: "deep.sweep.discard")
            static let target = String(localized: "deep.sweep.target")
            static let noTarget = String(localized: "deep.sweep.no_target")
            static let ledgerKind = String(localized: "deep.sweep.ledger_kind")
            static let noLedger = String(localized: "deep.sweep.no_ledger")
            static let applied = String(localized: "deep.sweep.applied")
            static let hint = String(localized: "deep.sweep.hint")

            static func queueSummary(confirmed: Int, pending: Int) -> String {
                String(
                    format: String(localized: "deep.sweep.queue_summary"),
                    Int64(confirmed), Int64(pending)
                )
            }
        }

        enum Bulk {
            static let selectAll = String(localized: "deep.bulk.select_all")
            static let deselectAll = String(localized: "deep.bulk.deselect_all")
            static let addOne = String(localized: "deep.bulk.add_one")
            static let removeOne = String(localized: "deep.bulk.remove_one")
            static let assignLocation = String(localized: "deep.bulk.assign_location")

            static func selected(_ count: Int) -> String {
                String(format: String(localized: "deep.bulk.selected"), Int64(count))
            }
        }
    }
}
