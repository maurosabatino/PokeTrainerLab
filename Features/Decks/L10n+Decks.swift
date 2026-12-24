import Foundation
import PokeTrainerLabDomain

extension L10n {
    enum Decks {
        static let title = String(localized: "decks.title")
        static let loading = String(localized: "decks.loading")
        static let importAction = String(localized: "decks.import_action")
        static let importDeck = String(localized: "decks.import_deck")
        static let emptyTitle = String(localized: "decks.empty_title")
        static let deleteDeck = String(localized: "decks.delete_deck")
        static let emptyDescription = String(localized: "decks.empty_description")
        static let loadError = String(localized: "decks.load_error")
        static let deleteError = String(localized: "decks.delete_error")

        enum Detail {
            static let copied = String(localized: "decks.detail.copied")
            static let loadError = String(localized: "decks.detail.load_error")
            static let missingCardsHeader = String(localized: "decks.detail.missing_cards_header")
            static let illegal = String(localized: "decks.detail.illegal")
            static let totalCards = String(localized: "decks.detail.total_cards")
            static let pokemon = String(localized: "decks.detail.pokemon")
            static let trainer = String(localized: "decks.detail.trainer")
            static let energy = String(localized: "decks.detail.energy")
            static let validationSection = String(localized: "decks.detail.validation_section")
            static let validDeck = String(localized: "decks.detail.valid_deck")
            static let format = String(localized: "decks.detail.format")
            static let ownedCards = String(localized: "decks.detail.owned_cards")

            static func ownedRequired(owned: Int, required: Int) -> String {
                String(
                    format: String(localized: "decks.detail.owned_required_format"),
                    Int64(owned), Int64(required)
                )
            }

            static func unresolved(_ count: Int) -> String {
                String(format: String(localized: "decks.detail.unresolved_format"), Int64(count))
            }

            static let alternativePrintingsHeader = String(
                localized: "decks.detail.alternative_printings_header"
            )

            static func alternativePrinting(
                setAbbreviation: String,
                collectorNumber: String,
                ownedCopies: Int
            ) -> String {
                String(
                    format: String(localized: "decks.detail.alternative_printing_owned"),
                    setAbbreviation,
                    collectorNumber,
                    ownedCopies
                )
            }
        }

        enum Validation {
            static func invalidTotal(current: Int, expected: Int) -> String {
                String(
                    format: String(localized: "decks.validation.invalid_total"),
                    Int64(current), Int64(expected)
                )
            }

            static func tooManyCopies(name: String, quantity: Int, maximum: Int) -> String {
                String(
                    format: String(localized: "decks.validation.too_many_copies"),
                    name, Int64(quantity), Int64(maximum)
                )
            }

            static func tooManyAceSpec(quantity: Int, maximum: Int) -> String {
                String(
                    format: String(localized: "decks.validation.too_many_ace_spec"),
                    Int64(quantity), Int64(maximum)
                )
            }

            static func tooManyRadiant(quantity: Int, maximum: Int) -> String {
                String(
                    format: String(localized: "decks.validation.too_many_radiant"),
                    Int64(quantity), Int64(maximum)
                )
            }

            static func unresolvedVariant(_ variantID: String) -> String {
                String(format: String(localized: "decks.validation.unresolved_variant"), variantID)
            }

            static func illegalInFormat(cardName: String, formatName: String, markText: String) -> String {
                String(
                    format: String(localized: "decks.validation.illegal_in_format"),
                    cardName, formatName, markText
                )
            }
        }

        enum Notes {
            static let section = String(localized: "decks.notes.section")
            static let noteTitle = String(localized: "decks.notes.title")
            static let body = String(localized: "decks.notes.body")
            static let save = String(localized: "decks.notes.save")
            static let retry = String(localized: "decks.notes.retry")
            static let loadError = String(localized: "decks.notes.load_error")
            static let saveError = String(localized: "decks.notes.save_error")
        }

        enum Probability {
            static let section = String(localized: "decks.probability.section")
            static let card = String(localized: "decks.probability.card")
            static let goingFirst = String(localized: "decks.probability.going_first")
            static let copiesInDeck = String(localized: "decks.probability.copies_in_deck")
            static let openingHand = String(localized: "decks.probability.opening_hand")
            static let turn = String(localized: "decks.probability.turn")
            static let cardsSeen = String(localized: "decks.probability.cards_seen")
            static let assumption = String(localized: "decks.probability.assumption")
        }

        enum HandSimulator {
            static let section = String(localized: "decks.hand_simulator.section")
            static let reshuffle = String(localized: "decks.hand_simulator.reshuffle")
            static let drawNext = String(localized: "decks.hand_simulator.draw_next")
            static let mulligan = String(localized: "decks.hand_simulator.mulligan")
            static let ambiguousBasic = String(localized: "decks.hand_simulator.ambiguous_basic")
            static let basicInHand = String(localized: "decks.hand_simulator.basic_in_hand")
            static let basicBadge = String(localized: "decks.hand_simulator.basic_badge")
            static let cardsInHand = String(localized: "decks.hand_simulator.cards_in_hand")
            static let cardsInDeck = String(localized: "decks.hand_simulator.cards_in_deck")
            static let emptyDeck = String(localized: "decks.hand_simulator.empty_deck")
            static let assumption = String(localized: "decks.hand_simulator.assumption")
        }

        enum Builder {
            static let addCard = String(localized: "decks.builder.add_card")
            static let searchPrompt = String(localized: "decks.builder.search_prompt")
            static let searchIdle = String(localized: "decks.builder.search_idle")
            static let inDeck = String(localized: "decks.builder.in_deck")
            static let done = String(localized: "decks.builder.done")
            static let removeCard = String(localized: "decks.builder.remove_card")
            static let decreaseQuantity = String(localized: "decks.builder.decrease_quantity")
            static let increaseQuantity = String(localized: "decks.builder.increase_quantity")
            static let copyLimitReached = String(localized: "decks.builder.copy_limit_reached")
            static let saveFailed = String(localized: "decks.builder.save_failed")
            static let emptyDeck = String(localized: "decks.builder.empty_deck")
        }

        enum Create {
            static let newDeck = String(localized: "decks.create.new_deck")
            static let namePlaceholder = String(localized: "decks.create.name_placeholder")
            static let create = String(localized: "decks.create.create")
            static let cancel = String(localized: "decks.create.cancel")
            static let failed = String(localized: "decks.create.failed")
        }

        enum Import {
            static let nameSection = String(localized: "decks.import.name_section")
            static let namePlaceholder = String(localized: "decks.import.name_placeholder")
            static let title = String(localized: "decks.import.title")
            static let save = String(localized: "decks.import.save")
            static let summary = String(localized: "decks.import.summary")
            static let resolvedCards = String(localized: "decks.import.resolved_cards")
            static let noCardsRecognized = String(localized: "decks.import.no_cards_recognized")
            static let searchError = String(localized: "decks.import.search_error")
            static let listSectionTitle = String(localized: "decks.import.list_section_title")

            static func warnings(_ count: Int) -> String {
                String(format: String(localized: "decks.import.warnings_format"), Int64(count))
            }

            static func unresolvedCount(_ count: Int) -> String {
                String(format: String(localized: "decks.import.unresolved_count"), Int64(count))
            }

            static func notFoundRow(setCode: String, collectorNumber: String) -> String {
                String(format: String(localized: "decks.import.not_found_row"), setCode, collectorNumber)
            }

            static func nameMismatch(imported: String, resolved: String) -> String {
                String(format: String(localized: "decks.import.name_mismatch"), imported, resolved)
            }
            static let supportedFormatsTitle = String(localized: "decks.import.supported_formats_title")
            static let formatPtcgl = String(localized: "decks.import.format_ptcgl")
            static let formatItalian = String(localized: "decks.import.format_italian")
            static let urlSectionTitle = String(localized: "decks.import.url_section_title")
            static let urlPlaceholder = String(localized: "decks.import.url_placeholder")
            static let urlFetch = String(localized: "decks.import.url_fetch")
            static let urlFooter = String(localized: "decks.import.url_footer")
            static let urlInvalid = String(localized: "decks.import.url_invalid")
            static let urlHTTPSOnly = String(localized: "decks.import.url_https_only")
            static let urlTooLarge = String(localized: "decks.import.url_too_large")
            static let urlUnsupportedContent = String(localized: "decks.import.url_unsupported_content")
            static let urlNetworkError = String(localized: "decks.import.url_network_error")
            static let urlNoDecklist = String(localized: "decks.import.url_no_decklist")

            static func urlHTTPError(_ status: Int) -> String {
                String(format: String(localized: "decks.import.url_http_error"), Int64(status))
            }

            static let formatFile = String(localized: "decks.import.format_file")
            static let fileButton = String(localized: "decks.import.file_button")
            static let fileFooter = String(localized: "decks.import.file_footer")
            static let fileInvalid = String(localized: "decks.import.file_invalid")
            static let fileTooLarge = String(localized: "decks.import.file_too_large")
            static let diagnosticsTitle = String(localized: "decks.import.diagnostics_title")
            static let ignoredLinesFooter = String(localized: "decks.import.ignored_lines_footer")
            static let unknownLinesFooter = String(localized: "decks.import.unknown_lines_footer")
            static let warningTruncated = String(localized: "decks.import.warning_truncated")

            static func fileUnsupportedVersion(_ version: Int) -> String {
                String(
                    format: String(localized: "decks.import.file_unsupported_version"),
                    Int64(version)
                )
            }

            static func ignoredLines(_ count: Int) -> String {
                String(format: String(localized: "decks.import.ignored_lines_format"), Int64(count))
            }

            static func unknownLines(_ count: Int) -> String {
                String(format: String(localized: "decks.import.unknown_lines_format"), Int64(count))
            }

            static func warningSectionCount(section: String, declared: Int, actual: Int) -> String {
                String(
                    format: String(localized: "decks.import.warning_section_count"),
                    section, Int64(declared), Int64(actual)
                )
            }

            static func warningTotalCount(declared: Int, actual: Int) -> String {
                String(
                    format: String(localized: "decks.import.warning_total_count"),
                    Int64(declared), Int64(actual)
                )
            }
        }

        enum Export {
            static let csv = String(localized: "decks.export.csv")
            static let json = String(localized: "decks.export.json")
        }

        enum Shopping {
            static let title = String(localized: "decks.shopping.title")
            static let entrySubtitle = String(localized: "decks.shopping.entry_subtitle")
            static let emptyTitle = String(localized: "decks.shopping.empty_title")
            static let emptyDescription = String(localized: "decks.shopping.empty_description")
            static let noDecksTitle = String(localized: "decks.shopping.no_decks_title")
            static let noDecksDescription = String(localized: "decks.shopping.no_decks_description")
            static let loadError = String(localized: "decks.shopping.load_error")
            static let copyList = String(localized: "decks.shopping.copy_list")
            static let shareList = String(localized: "decks.shopping.share_list")
            static let retry = String(localized: "decks.shopping.retry")

            static let planTitle = String(localized: "decks.shopping.plan_title")
            static let budgetLabel = String(localized: "decks.shopping.budget_label")
            static let budgetPlaceholder = String(localized: "decks.shopping.budget_placeholder")
            static let fitsBudget = String(localized: "decks.shopping.fits_budget")
            static let overBudget = String(localized: "decks.shopping.over_budget")
            static let noPrice = String(localized: "decks.shopping.no_price")
            static let priceDisclaimer = String(localized: "decks.shopping.price_disclaimer")

            static func planTotal(_ total: String) -> String {
                String(format: String(localized: "decks.shopping.plan_total"), total)
            }

            static func planRemaining(_ remaining: String) -> String {
                String(format: String(localized: "decks.shopping.plan_remaining"), remaining)
            }

            static func planOver(_ over: String) -> String {
                String(format: String(localized: "decks.shopping.plan_over"), over)
            }

            static func planUnpriced(_ count: Int) -> String {
                String(format: String(localized: "decks.shopping.plan_unpriced"), Int64(count))
            }

            static func lineEstimate(_ unitPrice: String, _ estimate: String) -> String {
                String(
                    format: String(localized: "decks.shopping.line_estimate"),
                    unitPrice, estimate
                )
            }

            static func searchOn(_ marketplace: String) -> String {
                String(format: String(localized: "decks.shopping.search_on"), marketplace)
            }

            static func summary(copies: Int, distinct: Int) -> String {
                String(
                    format: String(localized: "decks.shopping.summary_format"),
                    Int64(copies),
                    Int64(distinct)
                )
            }

            static func ownedRequired(owned: Int, required: Int) -> String {
                String(
                    format: String(localized: "decks.shopping.owned_required_format"),
                    Int64(owned),
                    Int64(required)
                )
            }

            static func neededBy(deckNames: String) -> String {
                String(
                    format: String(localized: "decks.shopping.needed_by_format"),
                    deckNames
                )
            }
        }

        /// Official Play! Pokémon deck list PDF export sheet.
        enum PDFExport {
            static let menu = String(localized: "decks.pdf_export.menu")
            static let title = String(localized: "decks.pdf_export.title")
            static let format = String(localized: "decks.pdf_export.format")
            static let saveToProfile = String(localized: "decks.pdf_export.save_to_profile")
            static let savedToProfile = String(localized: "decks.pdf_export.saved_to_profile")
            static let sharePDF = String(localized: "decks.pdf_export.share_pdf")
            static let missingTitle = String(localized: "decks.pdf_export.missing_title")
            static let missingPlayerName = String(localized: "decks.pdf_export.missing_player_name")
            static let missingPlayerID = String(localized: "decks.pdf_export.missing_player_id")
            static let missingDateOfBirth = String(localized: "decks.pdf_export.missing_date_of_birth")
            static let missingAgeDivision = String(localized: "decks.pdf_export.missing_age_division")
            static let preview = String(localized: "decks.pdf_export.preview")
            static let footnoteTotal = String(localized: "decks.pdf_export.footnote_total")
            static let footnoteUnresolved = String(localized: "decks.pdf_export.footnote_unresolved")

            static func totalWarning(_ total: Int) -> String {
                String(format: String(localized: "decks.pdf_export.total_warning"), Int64(total))
            }

            static func unresolvedWarning(_ count: Int) -> String {
                String(
                    format: String(localized: "decks.pdf_export.unresolved_warning"),
                    Int64(count)
                )
            }

            static func missingRegulationMarkWarning(_ count: Int) -> String {
                String(
                    format: String(localized: "decks.pdf_export.missing_reg_warning"),
                    Int64(count)
                )
            }
        }

        enum Section {
            static let pokemon = String(localized: "decks.section.pokemon")
            static let trainer = String(localized: "decks.section.trainer")
            static let energy = String(localized: "decks.section.energy")
            static let unknown = String(localized: "decks.section.unknown")
        }
    }
}

extension DeckSection {
    var displayName: String {
        switch self {
        case .pokemon: L10n.Decks.Section.pokemon
        case .trainer: L10n.Decks.Section.trainer
        case .energy: L10n.Decks.Section.energy
        case .unknown: L10n.Decks.Section.unknown
        }
    }
}

extension L10n.Decks {
    static let openDeck = String(localized: "decks.open_deck")
}

extension L10n.Decks.Builder {
    static let editorTitle = String(localized: "decks.builder.editor_title")
    static let edit = String(localized: "decks.builder.edit")
    static let replacePrinting = String(localized: "decks.builder.replace_printing")
    static let replacementQuantity = String(localized: "decks.builder.replacement_quantity")
    static let replacementChoices = String(localized: "decks.builder.replacement_choices")
    static let noReplacement = String(localized: "decks.builder.no_replacement")
    static let editConflict = String(localized: "decks.builder.edit_conflict")
    static let replacementInvalid = String(localized: "decks.builder.replacement_invalid")

    static func freeCopies(_ count: Int) -> String {
        String(format: String(localized: "decks.builder.free_copies_format"), Int64(count))
    }
    static let tools = String(localized: "decks.builder.tools")
    static let openCard = String(localized: "decks.builder.open_card")
    static let onlyMissing = String(localized: "decks.builder.only_missing")
    static let onlyOwned = String(localized: "decks.builder.only_owned")

    static func ownedPrinting(_ count: Int) -> String {
        String(format: String(localized: "decks.builder.owned_printing_format"), Int64(count))
    }

    static func printingInDeck(_ count: Int) -> String {
        String(format: String(localized: "decks.builder.printing_in_deck_format"), Int64(count))
    }
}
