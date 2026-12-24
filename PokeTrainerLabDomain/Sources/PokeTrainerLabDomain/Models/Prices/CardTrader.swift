import Foundation

/// CardTrader prices are bring-your-own-token (BYOK): the user pastes
/// their own CardTrader JWT in Settings, it lives only in the Keychain,
/// and nothing runs until they opt in. The app ships no token and no
/// CardTrader account, so there is no developer cost and no shared quota.
///
/// Honesty constraints baked into the types below:
/// - Marketplace data can be cached by CardTrader for up to 24 hours, so
///   a quote always carries `fetchedAt` and is never presented as live.
/// - The API exposes no delivery times: no type here models one, and the
///   UI must say delivery times are not available from the API.
/// - `can_sell_via_hub` is the Zero-eligibility flag; only offers with it
///   set count toward the Zero minimum and the deck-completion cost.

/// Minimum condition the user accepts for a Zero quote. Matching is by
/// rank, not exact string, because condition labels vary by game and
/// locale ("Near Mint", "near_mint", "NM", ...).
public enum CardTraderConditionPreference: String, Sendable, Hashable, Codable, CaseIterable {
    case any
    case nearMintOrBetter
    case mintOnly

    /// Rank of a raw API condition label; unknown labels rank 0 so a
    /// strict preference never silently accepts an unreadable condition.
    public static func rank(ofRawCondition raw: String?) -> Int {
        guard let raw else { return 0 }
        let normalized = raw.lowercased()
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .trimmingCharacters(in: .whitespaces)
        switch normalized {
        case "mint", "gem mint", "m":
            return 6
        case "near mint", "nm", "near mint/mint":
            return 5
        case "excellent", "ex", "lightly played", "lp", "slight play":
            return 4
        case "good", "gd", "moderately played", "mp", "played":
            return 3
        case "light played", "heavily played", "hp":
            return 2
        case "poor", "damaged":
            return 1
        default:
            if normalized.contains("near mint") { return 5 }
            if normalized.contains("mint") { return 6 }
            return 0
        }
    }

    public func accepts(rawCondition: String?) -> Bool {
        switch self {
        case .any:
            return true
        case .nearMintOrBetter:
            return Self.rank(ofRawCondition: rawCondition) >= 5
        case .mintOnly:
            return Self.rank(ofRawCondition: rawCondition) >= 6
        }
    }
}

/// User choices for CardTrader. Deliberately contains no token: the JWT
/// lives only in the Keychain (see `CardTraderTokenStoring`), never in
/// UserDefaults, backups, exports, or sync payloads.
public struct CardTraderPreferences: Sendable, Hashable, Codable {
    public var isEnabled: Bool
    /// CardTrader language code sent as `language=` (e.g. "it", "en").
    public var languageCode: String
    public var condition: CardTraderConditionPreference

    public init(
        isEnabled: Bool = false,
        languageCode: String = "it",
        condition: CardTraderConditionPreference = .nearMintOrBetter
    ) {
        self.isEnabled = isEnabled
        self.languageCode = languageCode
        self.condition = condition
    }

    public static let disabled = CardTraderPreferences()

    /// Languages offered in Settings, as CardTrader codes.
    public static let supportedLanguageCodes = ["it", "en", "de", "fr", "es", "pt", "ja"]
}

public protocol CardTraderPreferencesRepository: Sendable {
    func load() -> CardTraderPreferences
    func save(_ preferences: CardTraderPreferences)
}

/// Secure storage for the user's CardTrader JWT. The production
/// implementation is the iOS Keychain; tests use an in-memory fake.
/// Implementations must not log the token or copy it anywhere else.
public protocol CardTraderTokenStoring: Sendable {
    func loadToken() throws -> String?
    func saveToken(_ token: String) throws
    func removeToken() throws
}

/// One marketplace offer for a blueprint, as the API reports it.
/// `priceCents` is the seller's unit price; shipping, hub fees, and
/// delivery time are not part of this payload and are never invented.
public struct CardTraderOffer: Sendable, Hashable, Codable {
    public let blueprintID: Int
    public let priceCents: Int
    public let currencyCode: String
    public let quantity: Int
    public let rawCondition: String?
    public let rawLanguage: String?
    public let sellerUsername: String?
    /// `user.can_sell_via_hub`: the seller can fulfil through the Zero hub.
    public let isZeroEligible: Bool

    public init(
        blueprintID: Int, priceCents: Int, currencyCode: String, quantity: Int,
        rawCondition: String?, rawLanguage: String?, sellerUsername: String?,
        isZeroEligible: Bool
    ) {
        self.blueprintID = blueprintID
        self.priceCents = priceCents
        self.currencyCode = currencyCode
        self.quantity = quantity
        self.rawCondition = rawCondition
        self.rawLanguage = rawLanguage
        self.sellerUsername = sellerUsername
        self.isZeroEligible = isZeroEligible
    }

    /// Unit price in EUR, only when the offer is actually priced in EUR.
    /// Other currencies are never converted with an invented rate, and a
    /// zero/non-positive amount is "no price", never a real offer price.
    public var priceEUR: Double? {
        guard currencyCode.uppercased() == "EUR", priceCents > 0 else { return nil }
        return Double(priceCents) / 100
    }
}

/// The result of one marketplace lookup: Zero-eligible offers matching
/// the requested language/condition, cheapest first, plus honest counts
/// of everything the API returned for the blueprint.
public struct CardTraderQuote: Sendable, Hashable, Codable {
    public static let deviceCacheTTL: TimeInterval = 6 * 60 * 60
    public let blueprintID: Int
    public let languageCode: String
    public let condition: CardTraderConditionPreference
    /// Zero-eligible, condition-matching, EUR offers, cheapest first.
    /// Capped by the client; `zeroOfferCount` keeps the true total.
    public let zeroOffers: [CardTraderOffer]
    public let totalOfferCount: Int
    public let zeroOfferCount: Int
    /// When this device fetched the data. CardTrader may serve data
    /// cached for up to 24 hours on top of this, so the UI shows the
    /// fetch time and the cache disclaimer, never "live".
    public let fetchedAt: Date
    /// True when served from the on-device cache within its TTL.
    public let isFromDeviceCache: Bool

    public init(
        blueprintID: Int, languageCode: String,
        condition: CardTraderConditionPreference,
        zeroOffers: [CardTraderOffer], totalOfferCount: Int,
        zeroOfferCount: Int, fetchedAt: Date, isFromDeviceCache: Bool
    ) {
        self.blueprintID = blueprintID
        self.languageCode = languageCode
        self.condition = condition
        self.zeroOffers = zeroOffers
        self.totalOfferCount = totalOfferCount
        self.zeroOfferCount = zeroOfferCount
        self.fetchedAt = fetchedAt
        self.isFromDeviceCache = isFromDeviceCache
    }

    /// Cheapest really-priced Zero offer. Derived by scanning, not by
    /// trusting `zeroOffers.first`: a quote decoded from the device
    /// cache may still carry a zero-priced offer first, and that is
    /// "no price", not the minimum.
    public var cheapestZeroOffer: CardTraderOffer? {
        zeroOffers
            .filter { $0.priceEUR != nil }
            .min { ($0.priceEUR ?? .infinity) < ($1.priceEUR ?? .infinity) }
    }

    /// Cheapest Zero-eligible EUR unit price matching the preferences.
    /// Nil when no offer carries a real (positive) price.
    public var minimumZeroPriceEUR: Double? {
        cheapestZeroOffer?.priceEUR
    }

    public func markingDeviceCache() -> CardTraderQuote {
        CardTraderQuote(
            blueprintID: blueprintID, languageCode: languageCode,
            condition: condition, zeroOffers: zeroOffers,
            totalOfferCount: totalOfferCount, zeroOfferCount: zeroOfferCount,
            fetchedAt: fetchedAt, isFromDeviceCache: true
        )
    }
}

/// What a quote lookup needs, as typed data (no closure parameters).
public struct CardTraderQuoteRequest: Sendable, Hashable {
    public let blueprintID: Int
    public let languageCode: String
    public let condition: CardTraderConditionPreference
    /// Bypass the on-device cache (the API's own cache still applies).
    public let forceRefresh: Bool

    public init(
        blueprintID: Int, languageCode: String,
        condition: CardTraderConditionPreference, forceRefresh: Bool = false
    ) {
        self.blueprintID = blueprintID
        self.languageCode = languageCode
        self.condition = condition
        self.forceRefresh = forceRefresh
    }

    public var cacheKey: String {
        "\(blueprintID)|\(languageCode.lowercased())|\(condition.rawValue)"
    }
}

/// Identity returned by `GET /info` when the payload carries one. The
/// username is shown only as "connected as …" confirmation in Settings;
/// it is never persisted.
public struct CardTraderAccountInfo: Sendable, Hashable {
    public let username: String?

    public init(username: String?) {
        self.username = username
    }
}

/// Typed CardTrader failures. The UI maps each case to an honest
/// localized message; raw payloads (which can echo request details)
/// are never surfaced or logged, and the token never appears here.
public enum CardTraderError: Error, Sendable, Equatable {
    /// Opt-in is off or no token is stored: nothing was sent.
    case notConfigured
    /// HTTP 401: the token is missing, malformed, or expired.
    case unauthorized
    /// HTTP 403: the token is valid but not allowed (e.g. API access
    /// not enabled on the account, or the account is restricted).
    case forbidden
    /// HTTP 429 after the client's bounded backoff. `retryAfterSeconds`
    /// comes from the Retry-After header when CardTrader sends one.
    case rateLimited(retryAfterSeconds: Int?)
    case network
    case invalidResponse
    case server(statusCode: Int)
    case cancelled
}

/// A CardTrader expansion (set) as listed by `GET /expansions`.
public struct CardTraderExpansion: Sendable, Hashable, Codable, Identifiable {
    public let id: Int
    public let name: String
    public let code: String?
    public let gameID: Int?

    public init(id: Int, name: String, code: String?, gameID: Int? = nil) {
        self.id = id
        self.name = name
        self.code = code
        self.gameID = gameID
    }
}

/// A CardTrader blueprint (one printable product) from
/// `GET /blueprints/export?expansion_id=`. Collector number is optional
/// because the export does not guarantee it for every game/product.
public struct CardTraderBlueprint: Sendable, Hashable, Codable, Identifiable {
    public let id: Int
    public let name: String
    public let expansionID: Int
    public let collectorNumber: String?
    public let version: String?
    public let cardmarketIDs: Set<Int>?
    public let tcgPlayerID: Int?

    public init(
        id: Int, name: String, expansionID: Int,
        collectorNumber: String?, version: String?,
        cardmarketIDs: Set<Int>? = nil, tcgPlayerID: Int? = nil
    ) {
        self.id = id
        self.name = name
        self.expansionID = expansionID
        self.collectorNumber = collectorNumber
        self.version = version
        self.cardmarketIDs = cardmarketIDs
        self.tcgPlayerID = tcgPlayerID
    }
}

/// The local card a blueprint mapping is wanted for: name + collector
/// number + set identity from the TCGDex catalog. `variantID` keys the
/// persisted confirmed mapping.
public struct CardTraderCardReference: Sendable, Hashable {
    public let variantID: String
    public let name: String
    public let setCode: String
    public let setAbbreviation: String
    public let setName: String?
    public let collectorNumber: String
    public let language: CardLanguage?
    public let sourceProvider: CardSourceProvider?

    public init(
        variantID: String, name: String, setCode: String,
        setAbbreviation: String, setName: String?, collectorNumber: String,
        language: CardLanguage? = nil, sourceProvider: CardSourceProvider? = nil
    ) {
        self.variantID = variantID
        self.name = name
        self.setCode = setCode
        self.setAbbreviation = setAbbreviation
        self.setName = setName
        self.collectorNumber = collectorNumber
        self.language = language
        self.sourceProvider = sourceProvider
    }

    public init(card: PokemonCard, setName: String? = nil) {
        self.init(
            variantID: card.id, name: card.name, setCode: card.setCode,
            setAbbreviation: card.setAbbreviation, setName: setName,
            collectorNumber: card.collectorNumber.numerator,
            language: card.id == card.identity.variantID ? card.language : nil, sourceProvider: card.sourceMetadata.provider
        )
    }

    /// Canonical TCGdex identity (not a guessed translation or a sibling).
    public var tcgDexBaseVariantID: String? {
        guard sourceProvider == .tcgDex, let language,
              !setCode.isEmpty, !collectorNumber.isEmpty else { return nil }
        let base = "\(setCode)-\(collectorNumber)_\(language.identifier)"
        guard variantID == base || variantID.hasPrefix(base + "__") else { return nil }
        return base
    }

    public var tcgDexRemoteID: String? {
        tcgDexBaseVariantID == nil ? nil : "\(setCode)-\(collectorNumber)"
    }
}

/// Evidence from the exact canonical printing in a trusted catalog, never
/// inferred from translated labels or from aggregate prices of sibling foils.
public struct CardTraderMappingEvidence: Sendable, Hashable {
    public let variantID: String
    public let language: CardLanguage
    public let canonicalName: String?
    public let canonicalSetName: String?
    public let blueprintID: Int?
    public let cardmarketID: Int?
    public let tcgPlayerID: Int?
    public let permitsNameNumberAutomatic: Bool

    public init(variantID: String, language: CardLanguage, canonicalName: String? = nil,
                canonicalSetName: String? = nil, blueprintID: Int? = nil,
                cardmarketID: Int? = nil, tcgPlayerID: Int? = nil,
                permitsNameNumberAutomatic: Bool = false) {
        self.variantID = variantID
        self.language = language
        self.canonicalName = canonicalName
        self.canonicalSetName = canonicalSetName
        self.blueprintID = blueprintID.flatMap { $0 > 0 ? $0 : nil }
        self.cardmarketID = cardmarketID.flatMap { $0 > 0 ? $0 : nil }
        self.tcgPlayerID = tcgPlayerID.flatMap { $0 > 0 ? $0 : nil }
        self.permitsNameNumberAutomatic = permitsNameNumberAutomatic
    }

    public func matches(_ reference: CardTraderCardReference) -> Bool {
        reference.tcgDexBaseVariantID != nil && variantID == reference.variantID && language == reference.language
    }
}

public protocol CardTraderIdentityProviding: Sendable {
    func cardTraderEvidence(for reference: CardTraderCardReference) async throws -> CardTraderMappingEvidence?
}

/// How a persisted mapping came to exist. Automatic mappings are only
/// stored for an unambiguous name+number+set match; anything else needs
/// the user to pick a candidate, and that choice is what gets stored.
public enum CardTraderMappingSource: String, Sendable, Hashable, Codable {
    case automatic
    case userConfirmed
}

public struct CardTraderMapping: Sendable, Hashable, Codable {
    public let variantID: String
    public let blueprintID: Int
    public let source: CardTraderMappingSource
    public let confirmedAt: Date

    public init(
        variantID: String, blueprintID: Int,
        source: CardTraderMappingSource, confirmedAt: Date
    ) {
        self.variantID = variantID
        self.blueprintID = blueprintID
        self.source = source
        self.confirmedAt = confirmedAt
    }
}

/// Persisted confirmed mappings (variantID -> blueprint). Contains no
/// token and no prices; safe in UserDefaults, excluded from backup
/// export by simply never being read by the backup code.
public protocol CardTraderMappingStoring: Sendable {
    func mapping(forVariantID variantID: String) -> CardTraderMapping?
    func mappings(forVariantIDs variantIDs: Set<String>) -> [String: CardTraderMapping]
    func save(_ mapping: CardTraderMapping)
    func removeAllMappings()
}

public extension CardTraderMappingStoring {
    func mappings(forVariantIDs variantIDs: Set<String>) -> [String: CardTraderMapping] {
        var result: [String: CardTraderMapping] = [:]
        for id in variantIDs { result[id] = mapping(forVariantID: id) }
        return result
    }
}

/// On-device quote cache. Quotes contain public offer data only.
public protocol CardTraderQuoteCaching: Sendable {
    func cachedQuote(forKey key: String) -> CardTraderQuote?
    func cachedQuotes(forKeys keys: Set<String>) -> [String: CardTraderQuote]
    func save(_ quote: CardTraderQuote, forKey key: String)
    func removeAllQuotes()
}

public extension CardTraderQuoteCaching {
    func cachedQuotes(forKeys keys: Set<String>) -> [String: CardTraderQuote] {
        var result: [String: CardTraderQuote] = [:]
        for key in keys { result[key] = cachedQuote(forKey: key) }
        return result
    }
}

/// The CardTrader API boundary, as a typed protocol. `token` is passed
/// per call from the Keychain store and must travel only in the
/// `Authorization: Bearer` header: never in a URL, a log line, an error
/// message, or persisted state.
public protocol CardTraderProvider: Sendable {
    /// `GET /info`: validates the token without touching the marketplace.
    func validateToken(_ token: String) async throws -> CardTraderAccountInfo
    /// `GET /marketplace/products?blueprint_id=&language=`, reduced to
    /// the Zero minimum set for the requested condition.
    func quote(_ request: CardTraderQuoteRequest, token: String) async throws -> CardTraderQuote
    /// `GET /expansions`, for blueprint mapping.
    func expansions(token: String) async throws -> [CardTraderExpansion]
    /// `GET /blueprints/export?expansion_id=`, for blueprint mapping.
    func blueprints(expansionID: Int, token: String) async throws -> [CardTraderBlueprint]
}
