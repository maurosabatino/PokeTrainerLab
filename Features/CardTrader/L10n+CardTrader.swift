import Foundation
import PokeTrainerLabDomain

extension L10n {
    /// CardTrader BYOK strings (Settings, quote, watchlist, deck cost).
    enum CardTrader {
        static let sectionTitle = String(localized: "cardtrader.section_title")
        static let toggle = String(localized: "cardtrader.toggle")
        static let footer = String(localized: "cardtrader.footer")
        static let statusOff = String(localized: "cardtrader.status.off")
        static let statusNoToken = String(localized: "cardtrader.status.no_token")
        static let statusReady = String(localized: "cardtrader.status.ready")
        static let tokenLabel = String(localized: "cardtrader.token_label")
        static let tokenPlaceholder = String(localized: "cardtrader.token_placeholder")
        static let saveValidate = String(localized: "cardtrader.save_validate")
        static let validating = String(localized: "cardtrader.validating")
        static let validateSaved = String(localized: "cardtrader.validate_saved")
        static let removeToken = String(localized: "cardtrader.remove_token")
        static let removeConfirmTitle = String(localized: "cardtrader.remove_confirm.title")
        static let removeConfirmMessage = String(localized: "cardtrader.remove_confirm.message")
        static let tokenSaved = String(localized: "cardtrader.token_saved")
        static let tokenRemoved = String(localized: "cardtrader.token_removed")
        static let getTokenInstructions = String(localized: "cardtrader.get_token_instructions")
        static let privacyNote = String(localized: "cardtrader.privacy_note")
        static let languageLabel = String(localized: "cardtrader.language_label")
        static let conditionLabel = String(localized: "cardtrader.condition_label")
        static let conditionAny = String(localized: "cardtrader.condition.any")
        static let conditionNearMint = String(localized: "cardtrader.condition.near_mint")
        static let conditionMint = String(localized: "cardtrader.condition.mint")
        static let errorNotConfigured = String(localized: "cardtrader.error.not_configured")
        static let errorUnauthorized = String(localized: "cardtrader.error.unauthorized")
        static let errorForbidden = String(localized: "cardtrader.error.forbidden")
        static let errorRateLimited = String(localized: "cardtrader.error.rate_limited")
        static let errorNetwork = String(localized: "cardtrader.error.network")
        static let errorInvalidResponse = String(localized: "cardtrader.error.invalid_response")
        static let errorCancelled = String(localized: "cardtrader.error.cancelled")
        static let errorKeychain = String(localized: "cardtrader.error.keychain")
        static let quoteTitle = String(localized: "cardtrader.quote.title")
        static let quoteNoZeroOffers = String(localized: "cardtrader.quote.no_zero_offers")
        static let quoteCacheNote = String(localized: "cardtrader.quote.cache_note")
        static let quoteNoDeliveryNote = String(localized: "cardtrader.quote.no_delivery_note")
        static let quoteRefresh = String(localized: "cardtrader.quote.refresh")
        static let quoteLoading = String(localized: "cardtrader.quote.loading")
        static let quoteDisabledHint = String(localized: "cardtrader.quote.disabled_hint")
        static let quoteNoTokenHint = String(localized: "cardtrader.quote.no_token_hint")
        static let mappingNotFound = String(localized: "cardtrader.mapping.not_found")
        static let mappingAmbiguousTitle = String(localized: "cardtrader.mapping.ambiguous_title")
        static let mappingAmbiguousHint = String(localized: "cardtrader.mapping.ambiguous_hint")
        static let watchBelowThreshold = String(localized: "cardtrader.watch.below_threshold")
        static let deckCostTitle = String(localized: "cardtrader.deck_cost.title")
        static let deckCostButton = String(localized: "cardtrader.deck_cost.button")
        static let deckCostNote = String(localized: "cardtrader.deck_cost.note")
        static let deckCostLoading = String(localized: "cardtrader.deck_cost.loading")

        static func statusConnectedAs(_ username: String) -> String {
            String(format: String(localized: "cardtrader.status.connected_as"), username)
        }
        static func quoteMinimumZero(_ price: String) -> String {
            String(format: String(localized: "cardtrader.quote.minimum_zero"), price)
        }
        static func quoteOffersCount(matching: Int, total: Int) -> String {
            String(
                format: String(localized: "cardtrader.quote.offers_count"),
                Int64(matching), Int64(total)
            )
        }
        static func quoteSeller(_ username: String) -> String {
            String(format: String(localized: "cardtrader.quote.seller"), username)
        }
        static func quoteFetchedAt(_ date: String) -> String {
            String(format: String(localized: "cardtrader.quote.fetched_at"), date)
        }
        static func watchPrice(_ price: String) -> String {
            String(format: String(localized: "cardtrader.watch.price"), price)
        }
        static func watchNotificationBody(
            cardName: String, price: String, threshold: String
        ) -> String {
            String(
                format: String(localized: "cardtrader.watch.notification_body"),
                cardName, price, threshold
            )
        }
        static func deckCostTotal(_ total: String) -> String {
            String(format: String(localized: "cardtrader.deck_cost.total"), total)
        }
        static func deckCostUnpriced(_ count: Int) -> String {
            String(
                format: String(localized: "cardtrader.deck_cost.unpriced"),
                Int64(count)
            )
        }
        static func deckCostPartial(_ count: Int) -> String {
            String(
                format: String(localized: "cardtrader.deck_cost.partial"),
                Int64(count)
            )
        }
        static func deckCostAmbiguous(_ count: Int) -> String {
            String(
                format: String(localized: "cardtrader.deck_cost.ambiguous"),
                Int64(count)
            )
        }
        static func deckCostFailed(_ count: Int) -> String {
            String(
                format: String(localized: "cardtrader.deck_cost.failed"),
                Int64(count)
            )
        }
        static func deckCostLine(unit: String, covered: String) -> String {
            String(
                format: String(localized: "cardtrader.deck_cost.line"),
                unit, covered
            )
        }
        static func deckCostCovered(covered: Int, missing: Int) -> String {
            String(
                format: String(localized: "cardtrader.deck_cost.covered"),
                Int64(covered), Int64(missing)
            )
        }

        static func conditionLabel(_ condition: CardTraderConditionPreference) -> String {
            switch condition {
            case .any: conditionAny
            case .nearMintOrBetter: conditionNearMint
            case .mintOnly: conditionMint
            }
        }

        static func errorText(_ error: CardTraderError) -> String {
            switch error {
            case .notConfigured:
                errorNotConfigured
            case .unauthorized:
                errorUnauthorized
            case .forbidden:
                errorForbidden
            case .rateLimited(let retryAfterSeconds):
                if let retryAfterSeconds {
                    String(
                        format: String(localized: "cardtrader.error.rate_limited_retry"),
                        Int64(retryAfterSeconds)
                    )
                } else {
                    errorRateLimited
                }
            case .network:
                errorNetwork
            case .invalidResponse:
                errorInvalidResponse
            case .server(let statusCode):
                String(
                    format: String(localized: "cardtrader.error.server"),
                    Int64(statusCode)
                )
            case .cancelled:
                errorCancelled
            }
        }
    }
}
