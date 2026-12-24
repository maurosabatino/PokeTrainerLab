import Foundation
import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain

/// The common card browser draws only the lightweight catalog projection.
/// Expansion editing optionally retains its real variants; owned collection
/// items need not decode or reconstruct full PokemonCard payloads to render.
protocol CardBrowserItem: Identifiable, Hashable where ID == String {
    var browserCard: CardSummary { get }
    var browserVariantCount: Int { get }
    var browserEditingVariants: [PokemonCard] { get }
    var browserShowsCopyCount: Bool { get }
    var browserShowsIllustrator: Bool { get }
}

extension CardBrowserItem {
    var browserEditingVariants: [PokemonCard] { [] }
    var browserShowsCopyCount: Bool { false }
    var browserShowsIllustrator: Bool { false }
    var browserHasMultipleVariants: Bool { browserVariantCount > 1 }
}

extension CardCollectionSlot: CardBrowserItem {
    var browserCard: CardSummary { CardSummary(card: representativeCard) }
    var browserVariantCount: Int { variantsCount }
    var browserEditingVariants: [PokemonCard] { variants }
}

extension MyCollectionDisplayItem: CardBrowserItem {
    var browserCard: CardSummary { representative.summary }
    var browserVariantCount: Int { variantCount }
    var browserShowsCopyCount: Bool { true }
    var browserShowsIllustrator: Bool { true }
}

extension PokedexPrinting: CardBrowserItem {
    var browserCard: CardSummary { CardSummary(card: representative) }
    var browserVariantCount: Int { variants.count }
    var browserShowsCopyCount: Bool { true }
}

extension CatalogPrintingSlot: CardBrowserItem {
    var browserCard: CardSummary { CardSummary(card: representative) }
    var browserVariantCount: Int { variants.count }
}

enum ExpansionCardLayout: String, Codable, CaseIterable {
    case grid, list, binder
}

struct ExpansionGridOptions: Codable, Equatable {
    var columns = 3
    var showName = false
    var showNumber = false
    var showSetCode = false
    var showOwnership = false
    var showPrice: Bool?
    var grayMissingArtwork: Bool?

    var priceVisible: Bool {
        get { showPrice ?? false }
        set { showPrice = newValue }
    }

    var effectiveColumns: Int { min(4, max(2, columns)) }
}

struct ExpansionListOptions: Codable, Equatable {
    var isCompact = true
    var showName = true
    var showNumber = true
    var showSetCode = false
    var showFinish = false
    var showPrice = false
    var showQuantity = true
    var quickEdit = false
    var grayMissingArtwork: Bool?
}

struct ExpansionBinderOptions: Codable, Equatable {
    var pocketsPerPage = 9
    var skipFirstPage = false
    var rememberPage = true
    var grayMissingArtwork: Bool?

    static let pocketChoices = [4, 9, 12, 15, 16, 20, 25]
    static func dimensions(for pocketsPerPage: Int) -> (columns: Int, rows: Int) {
        switch pocketsPerPage {
        case 4: (2, 2)
        case 12: (4, 3)
        case 15: (5, 3)
        case 16: (4, 4)
        case 20: (5, 4)
        case 25: (5, 5)
        default: (3, 3)
        }
    }

    var columns: Int { Self.dimensions(for: pocketsPerPage).columns }
    var rows: Int { Self.dimensions(for: pocketsPerPage).rows }
}

struct ExpansionPresentation: Codable, Equatable {
    var layout: ExpansionCardLayout = .grid
    var grid = ExpansionGridOptions()
    var list = ExpansionListOptions()
    var binder = ExpansionBinderOptions()

    /// Missing settings in older saved presentations preserve the original
    /// default: full colour in grid/list, grayscale only in the binder.
    var graysMissingArtwork: Bool {
        get {
            switch layout {
            case .grid: grid.grayMissingArtwork ?? false
            case .list: list.grayMissingArtwork ?? false
            case .binder: binder.grayMissingArtwork ?? true
            }
        }
        set {
            switch layout {
            case .grid: grid.grayMissingArtwork = newValue
            case .list: list.grayMissingArtwork = newValue
            case .binder: binder.grayMissingArtwork = newValue
            }
        }
    }

    static func desaturatesArtwork(enabled: Bool, isOwned: Bool?) -> Bool {
        enabled && isOwned == false
    }
}

/// Each set/language remembers its layout and independent settings. A new
/// set initially inherits the previous global list/mosaic choice if present.
struct ExpansionPresentationStore {
    var defaults: UserDefaults = .standard

    func load(set: CardSet) -> ExpansionPresentation {
        if let data = defaults.data(forKey: key(set)),
           let saved = try? JSONDecoder().decode(ExpansionPresentation.self, from: data) {
            return saved
        }
        let oldKey = PTLCollectionLayout.storageKey(screenID: "expansionCards")
        return ExpansionPresentation(layout: defaults.string(forKey: oldKey) == "list" ? .list : .grid)
    }

    func save(_ value: ExpansionPresentation, set: CardSet) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: key(set))
    }

    func page(set: CardSet) -> Int { max(0, defaults.integer(forKey: key(set) + ".page")) }

    func savePage(_ page: Int, set: CardSet) {
        defaults.set(max(0, page), forKey: key(set) + ".page")
    }

    /// Reuse the same configuration for cross-set browsers while keeping
    /// independent saved choices. Migrate each screen's previous list/grid
    /// selection, without touching any existing per-expansion preferences.
    func load(scope: String, defaultLayout: ExpansionCardLayout = .grid, ownedCollection: Bool = false) -> ExpansionPresentation {
        if let data = defaults.data(forKey: scopeKey(scope)),
           let saved = try? JSONDecoder().decode(ExpansionPresentation.self, from: data) {
            return saved
        }
        let oldKey = PTLCollectionLayout.storageKey(screenID: scope)
        let layout = defaults.string(forKey: oldKey).flatMap(ExpansionCardLayout.init(rawValue:)) ?? defaultLayout
        var value = ExpansionPresentation(layout: layout)
        value.grid.showName = ownedCollection
        value.grid.showNumber = true
        value.grid.showSetCode = true
        value.grid.showOwnership = true
        value.grid.priceVisible = ownedCollection
        value.list.showSetCode = true
        value.list.showPrice = ownedCollection
        return value
    }

    func save(_ value: ExpansionPresentation, scope: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: scopeKey(scope))
    }

    func page(scope: String) -> Int { max(0, defaults.integer(forKey: scopeKey(scope) + ".page")) }

    func savePage(_ value: Int, scope: String) {
        defaults.set(max(0, value), forKey: scopeKey(scope) + ".page")
    }

    private func scopeKey(_ scope: String) -> String {
        "pokeTrainerLab.cardBrowser.presentation.v1.\(scope)"
    }

    private func key(_ set: CardSet) -> String {
        "pokeTrainerLab.expansion.presentation.v1.\(set.language.identifier).\(set.code)"
    }
}

enum ExpansionPresentationText {
    static let collectedCards = String(localized: "expansion.presentation.collected_cards")
    static let collectedPrintings = String(localized: "expansion.presentation.collected_printings")
    static let grid = String(localized: "expansion.presentation.grid")
    static let binder = String(localized: "expansion.presentation.binder")
    static let grouped = String(localized: "expansion.presentation.grouped")
    static let separated = String(localized: "expansion.presentation.separated")
    static let variants = String(localized: "expansion.presentation.variants")
    static let cachedPrice = String(localized: "expansion.presentation.cached_price")
    static let noPrice = String(localized: "expansion.presentation.no_price")
    static let choosePrinting = String(localized: "expansion.presentation.choose_printing")
    static let copiesInLanguage = String(localized: "expansion.presentation.copies_in_language")

    static func title(_ layout: ExpansionCardLayout) -> String {
        switch layout {
        case .grid: grid
        case .list: L10n.Common.layoutList
        case .binder: binder
        }
    }
}

/// Prices are for the exact printing shown by the slot, never a sibling
/// foil or another set. Prefer a valid CardTrader Zero quote, otherwise use
/// the stored Cardmarket EUR estimate (only when the source is enabled).
enum ExpansionCachedPriceLookup {
    struct Request: Equatable, Sendable {
        let cardTraderIDs: Set<String>
        let cardmarketIDs: Set<String>
        let preferences: MarketplacePreferences

        var ids: Set<String> { cardTraderIDs.union(cardmarketIDs) }
    }

    static func request<Slot: CardBrowserItem>(for slots: [Slot], preferences: MarketplacePreferences) -> Request {
        let cardTraderIDs = Set(slots.compactMap { slot -> String? in
            let card = slot.browserCard
            return preferences.isEnabled(.cardTrader, for: card.language) ? card.identity.variantID : nil
        })
        return Request(cardTraderIDs: cardTraderIDs, cardmarketIDs: ids(for: slots, preferences: preferences),
                       preferences: preferences)
    }

    static func cardTraderValues(
        request: Request, preferences: CardTraderPreferences, mappings: any CardTraderMappingStoring,
        quotes: any CardTraderQuoteCaching, now: Date = .now
    ) -> [String: Double] {
        guard preferences.isEnabled, !request.cardTraderIDs.isEmpty else { return [:] }
        let language = request.preferences.primaryLanguageCode ?? preferences.languageCode
        let condition = request.preferences.minimumCondition.cardTraderCondition
        let found = mappings.mappings(forVariantIDs: request.cardTraderIDs)
        var requests: [String: CardTraderQuoteRequest] = [:]
        for (id, mapping) in found where request.cardTraderIDs.contains(id) && mapping.variantID == id {
            requests[id] = .init(blueprintID: mapping.blueprintID, languageCode: language, condition: condition)
        }
        let cached = quotes.cachedQuotes(forKeys: Set(requests.values.map(\.cacheKey)))
        var values: [String: Double] = [:]
        for (id, lookup) in requests {
            guard let quote = cached[lookup.cacheKey], quote.blueprintID == lookup.blueprintID,
                  quote.languageCode.lowercased() == lookup.languageCode.lowercased(), quote.condition == lookup.condition,
                  now.timeIntervalSince(quote.fetchedAt) >= 0,
                  now.timeIntervalSince(quote.fetchedAt) < CardTraderQuote.deviceCacheTTL,
                  let price = quote.minimumZeroPriceEUR, price.isFinite, price > 0 else { continue }
            values[id] = price
        }
        return values
    }

    static func preferred(cardTrader: [String: Double], cardmarket: [String: Double]) -> [String: Double] {
        cardmarket.merging(cardTrader) { _, preferred in preferred }
    }

    static func ids<Slot: CardBrowserItem>(for slots: [Slot], preferences: MarketplacePreferences) -> Set<String> {
        Set(slots.compactMap { slot in
            let card = slot.browserCard
            let priceID = "\(card.setCode)-\(card.collectorNumber.numerator)_\(card.language.identifier)"
            guard card.sourceProvider == .tcgDex, card.identity.variantID == priceID,
                  preferences.isEnabled(.cardmarket, for: card.language) else { return nil }
            return priceID
        })
    }

    static func values(records: [CardPricing], requested: Set<String>) -> [String: Double] {
        let evaluator = EvaluatePriceWatchUseCase()
        var result: [String: Double] = [:]
        for record in records where requested.contains(record.variantID) && record.sourceProvider == .tcgDex {
            guard record.variantID.hasSuffix("_\(record.language.identifier)") else { continue }
            let entries = record.entries.filter { $0.variant?.isEmpty != false }
            let base = CardPricing(variantID: record.variantID, language: record.language,
                                   sourceProvider: record.sourceProvider, entries: entries)
            if let price = evaluator.cachedPriceEUR(pricing: base) {
                result[record.variantID] = price
            }
        }
        return result
    }
}
