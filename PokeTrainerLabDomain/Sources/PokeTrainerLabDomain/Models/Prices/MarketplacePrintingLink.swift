import Foundation

/// A product is only linked when it is tied to the selected catalog printing.
/// The UI labels unmapped results as search, never as an exact destination.
public struct MarketplacePrintingLink: Identifiable, Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case exactProduct
        case search
    }

    public var id: MarketplaceSearch { marketplace }
    public let marketplace: MarketplaceSearch
    public let url: URL
    public let kind: Kind

    public init?(
        marketplace: MarketplaceSearch,
        card: PokemonCard,
        pricing: CardPricing?,
        cardTraderMapping: CardTraderMapping?,
        preferences: MarketplacePreferences? = nil
    ) {
        self.marketplace = marketplace
        let exact: URL?
        switch marketplace {
        case .cardTrader:
            let mapping = cardTraderMapping.flatMap { value in
                value.variantID == card.id && value.blueprintID > 0 ? value : nil
            }
            let userConfirmed = mapping?.source == .userConfirmed ? mapping?.blueprintID : nil
            let providerID = Self.verifiedPricing(card: card, pricing: pricing)?
                .cardTraderBlueprintIDsByPrinting?[card.identity.variantID].flatMap { $0 > 0 ? $0 : nil }
            exact = (userConfirmed ?? providerID ?? mapping?.blueprintID).flatMap {
                URL(string: "https://www.cardtrader.com/en-EU/cards/\($0)")
            }
        case .cardmarket:
            exact = Self.cardmarketProductID(card: card, pricing: pricing).flatMap {
                Self.cardmarketURL(productID: $0, card: card, preferences: preferences)
            }
        }
        if let exact {
            url = exact
            kind = .exactProduct
        } else {
            let name = card.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return nil }
            let collectorCode = card.setAbbreviation + card.collectorNumber.numerator
            let query = marketplace == .cardmarket ? "\(name) \(collectorCode)" : name
            guard let fallback = marketplace.searchURL(cardName: query) else { return nil }
            url = fallback
            kind = .search
        }
    }

    private static func cardmarketURL(productID: Int, card: PokemonCard, preferences: MarketplacePreferences?) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "www.cardmarket.com"
        components.path = "/en/Pokemon/Products"
        var query = [URLQueryItem(name: "idProduct", value: String(productID))]
        if let preferences {
            // Public Cardmarket language IDs, and product-page offer filters.
            let languageIDs = ["en": 1, "fr": 2, "de": 3, "es": 4, "it": 5, "ja": 7, "pt": 8]
            let codes = card.language == .japanese ? ["ja"] : preferences.languageCodes.filter { $0 != "ja" }
            let ids = codes.compactMap { languageIDs[$0] }.map(String.init)
            if !ids.isEmpty { query.append(.init(name: "language", value: ids.joined(separator: ","))) }
            switch preferences.minimumCondition {
            case .any: break
            case .nearMintOrBetter: query.append(.init(name: "minCondition", value: "2"))
            case .mintOnly: query.append(.init(name: "minCondition", value: "1"))
            }
        }
        components.queryItems = query
        return components.url
    }

    private static func verifiedPricing(card: PokemonCard, pricing: CardPricing?) -> CardPricing? {
        guard let pricing, pricing.sourceProvider == .tcgDex, card.sourceMetadata.provider == .tcgDex,
              pricing.language == card.language, card.id == card.identity.variantID else { return nil }
        let baseID = "\(card.setCode)-\(card.collectorNumber.numerator)_\(card.language.identifier)"
        return pricing.variantID == baseID ? pricing : nil
    }

    private static func cardmarketProductID(card: PokemonCard, pricing: CardPricing?) -> Int? {
        guard let pricing = verifiedPricing(card: card, pricing: pricing) else { return nil }
        let baseID = pricing.variantID
        if let productIDs = pricing.cardmarketProductIDsByPrinting {
            // Detailed IDs take precedence over a product-level price.
            return productIDs[card.identity.variantID].flatMap { $0 > 0 ? $0 : nil }
        }
        // Older caches only know the base product; a stamped/special
        // sibling must never borrow its number from this aggregate.
        guard card.id == baseID, card.identity.variantID == baseID else { return nil }
        let ids = Set(pricing.entries.compactMap { entry -> Int? in
            guard entry.market == .cardmarket, let rawID = entry.productID,
                  let id = Int(rawID), id > 0 else { return nil }
            return id
        })
        return ids.count == 1 ? ids.first : nil
    }
}
