import Foundation

/// Which card catalog a marketplace selection applies to. Mirrors
/// the Collezione scope: the international catalog (every language
/// except Japanese) and the separate Japanese catalog.
public enum MarketplaceCatalog: String, Sendable, Hashable, Codable, CaseIterable {
    case international
    case japanese

    public init(cardLanguage: CardLanguage) {
        self = cardLanguage == .japanese ? .japanese : .international
    }
}

/// Marketplaces shown for one catalog. Both default to enabled,
/// with CardTrader primary: it is always listed first (Settings,
/// source chips, comparison, external links) and wins an exact-price
/// tie for the best-price hero. Primary is ordering, not a price
/// override — a cheaper Cardmarket offer still wins the hero.
public struct MarketplaceCatalogSelection: Sendable, Hashable, Codable {
    public var isCardTraderEnabled: Bool
    public var isCardmarketEnabled: Bool

    public init(
        isCardTraderEnabled: Bool = true,
        isCardmarketEnabled: Bool = true
    ) {
        self.isCardTraderEnabled = isCardTraderEnabled
        self.isCardmarketEnabled = isCardmarketEnabled
    }

    public func isEnabled(_ marketplace: MarketplaceSearch) -> Bool {
        switch marketplace {
        case .cardTrader: isCardTraderEnabled
        case .cardmarket: isCardmarketEnabled
        }
    }

    public mutating func setEnabled(
        _ enabled: Bool, for marketplace: MarketplaceSearch
    ) {
        switch marketplace {
        case .cardTrader: isCardTraderEnabled = enabled
        case .cardmarket: isCardmarketEnabled = enabled
        }
    }

    /// Enabled marketplaces in presentation order (CardTrader first).
    public var enabledMarketplaces: [MarketplaceSearch] {
        MarketplaceSearch.allCases.filter { isEnabled($0) }
    }

    public var hasAnyEnabled: Bool {
        isCardTraderEnabled || isCardmarketEnabled
    }

    private enum CodingKeys: String, CodingKey {
        case isCardTraderEnabled
        case isCardmarketEnabled
    }

    /// Missing keys decode as enabled, so a stored value written by
    /// an older build never silently hides a marketplace the user
    /// did not turn off.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        isCardTraderEnabled = try container.decodeIfPresent(
            Bool.self, forKey: .isCardTraderEnabled
        ) ?? true
        isCardmarketEnabled = try container.decodeIfPresent(
            Bool.self, forKey: .isCardmarketEnabled
        ) ?? true
    }
}

/// Where external marketplace links open.
public enum MarketplaceLinkOpening: String, Sendable, Hashable, Codable, CaseIterable {
    /// In-app Safari sheet (`SFSafariViewController`).
    case inApp
    /// The system browser.
    case browser
}

/// Minimum acceptable condition for marketplace offers. Same scale
/// the CardTrader quote already filters by, kept as its own type so
/// the preference is marketplace-wide, not CardTrader-only.
public enum MarketplaceMinimumCondition: String, Sendable, Hashable, Codable, CaseIterable {
    case any
    case nearMintOrBetter
    case mintOnly

    public var cardTraderCondition: CardTraderConditionPreference {
        switch self {
        case .any: .any
        case .nearMintOrBetter: .nearMintOrBetter
        case .mintOnly: .mintOnly
        }
    }
}

/// User choices for card prices ("Prezzi" in Settings): which
/// marketplaces show per catalog, where their links open, and the
/// minimum condition / preferred languages for offers.
///
/// Visibility is deliberately separate from the CardTrader BYOK
/// opt-in (`CardTraderPreferences.isEnabled`): that one gates
/// sending the user's token to the CardTrader API, this one gates
/// showing the marketplace at all. A marketplace disabled for the
/// card's catalog is hidden from the card-detail prices (hero,
/// chips, comparison, per-market detail, external link); the watch
/// threshold there hides only when both are off for that catalog.
///
/// Condition/languages apply where support is real: the CardTrader
/// quote in card detail (API `language=` + condition filter, using
/// the first selected language). The marketplace *search* pages the
/// app links to expose no verified condition/language URL
/// parameters, so none are appended to those URLs — inventing
/// parameters that silently do nothing would be worse than saying
/// so. Cardmarket product pages do support `language=` /
/// `minCondition=`, but the app stores no verified product-page URL
/// to attach them to yet.
///
/// The watchlist consults these preferences per catalog too: a
/// disabled marketplace is not fetched, evaluated, notified or
/// linked for a watched printing of that catalog (the card shows
/// the source as hidden instead of a stale price).
public struct MarketplacePreferences: Sendable, Hashable, Codable {
    public var international: MarketplaceCatalogSelection
    public var japanese: MarketplaceCatalogSelection
    public var linkOpening: MarketplaceLinkOpening
    public var minimumCondition: MarketplaceMinimumCondition
    /// Preferred offer languages, in supported-code order. Empty
    /// means no language preference.
    public var languageCodes: [String]

    public init(
        international: MarketplaceCatalogSelection = MarketplaceCatalogSelection(),
        japanese: MarketplaceCatalogSelection = MarketplaceCatalogSelection(),
        linkOpening: MarketplaceLinkOpening = .browser,
        minimumCondition: MarketplaceMinimumCondition = .nearMintOrBetter,
        languageCodes: [String] = ["it"]
    ) {
        self.international = international
        self.japanese = japanese
        self.linkOpening = linkOpening
        self.minimumCondition = minimumCondition
        self.languageCodes = Self.normalizedLanguageCodes(languageCodes)
    }

    public static let `default` = MarketplacePreferences()

    /// The primary marketplace, always presented first.
    public static let primaryMarketplace = MarketplaceSearch.cardTrader

    /// Languages offered in Settings, as marketplace codes.
    public static let supportedLanguageCodes =
        CardTraderPreferences.supportedLanguageCodes

    public func selection(
        for catalog: MarketplaceCatalog
    ) -> MarketplaceCatalogSelection {
        switch catalog {
        case .international: international
        case .japanese: japanese
        }
    }

    /// Selection for the catalog a card language belongs to
    /// (Japanese printings have their own catalog).
    public func selection(
        for cardLanguage: CardLanguage
    ) -> MarketplaceCatalogSelection {
        selection(for: MarketplaceCatalog(cardLanguage: cardLanguage))
    }

    public func isEnabled(
        _ marketplace: MarketplaceSearch, for cardLanguage: CardLanguage
    ) -> Bool {
        selection(for: cardLanguage).isEnabled(marketplace)
    }

    public mutating func setEnabled(
        _ enabled: Bool,
        for marketplace: MarketplaceSearch,
        in catalog: MarketplaceCatalog
    ) {
        switch catalog {
        case .international:
            international.setEnabled(enabled, for: marketplace)
        case .japanese:
            japanese.setEnabled(enabled, for: marketplace)
        }
    }

    public mutating func setLanguage(_ code: String, enabled: Bool) {
        var codes = languageCodes
        if enabled {
            if !codes.contains(code) { codes.append(code) }
        } else {
            codes.removeAll { $0 == code }
        }
        languageCodes = Self.normalizedLanguageCodes(codes)
    }

    /// First preferred language, for single-language consumers such
    /// as the CardTrader API quote.
    public var primaryLanguageCode: String? { languageCodes.first }

    static func normalizedLanguageCodes(_ codes: [String]) -> [String] {
        supportedLanguageCodes.filter { codes.contains($0) }
    }

    private enum CodingKeys: String, CodingKey {
        case international
        case japanese
        case linkOpening
        case minimumCondition
        case languageCodes
        // Legacy flat selection (pre per-catalog), read as the
        // international catalog so an earlier stored value survives.
        case isCardTraderEnabled
        case isCardmarketEnabled
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let international = try container.decodeIfPresent(
            MarketplaceCatalogSelection.self, forKey: .international
        ) {
            self.international = international
        } else {
            international = MarketplaceCatalogSelection(
                isCardTraderEnabled: try container.decodeIfPresent(
                    Bool.self, forKey: .isCardTraderEnabled
                ) ?? true,
                isCardmarketEnabled: try container.decodeIfPresent(
                    Bool.self, forKey: .isCardmarketEnabled
                ) ?? true
            )
        }
        japanese = try container.decodeIfPresent(
            MarketplaceCatalogSelection.self, forKey: .japanese
        ) ?? MarketplaceCatalogSelection()
        linkOpening = try container.decodeIfPresent(
            MarketplaceLinkOpening.self, forKey: .linkOpening
        ) ?? .browser
        minimumCondition = try container.decodeIfPresent(
            MarketplaceMinimumCondition.self, forKey: .minimumCondition
        ) ?? .nearMintOrBetter
        languageCodes = Self.normalizedLanguageCodes(
            try container.decodeIfPresent(
                [String].self, forKey: .languageCodes
            ) ?? ["it"]
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(international, forKey: .international)
        try container.encode(japanese, forKey: .japanese)
        try container.encode(linkOpening, forKey: .linkOpening)
        try container.encode(minimumCondition, forKey: .minimumCondition)
        try container.encode(languageCodes, forKey: .languageCodes)
    }
}

public protocol MarketplacePreferencesRepository: Sendable {
    func load() -> MarketplacePreferences
    func save(_ preferences: MarketplacePreferences)
}
