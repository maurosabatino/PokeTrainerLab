import Foundation
import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain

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

/// Prices are for the exact base printing shown by the slot, never a sibling
/// foil or another set. Read only the stored Cardmarket EUR estimates.
enum ExpansionCachedPriceLookup {
    static func ids(for slots: [CardCollectionSlot], preferences: MarketplacePreferences) -> Set<String> {
        Set(slots.compactMap { slot in
            let card = slot.representativeCard
            let priceID = "\(card.setCode)-\(card.collectorNumber.numerator)_\(card.language.identifier)"
            guard card.sourceMetadata.provider == .tcgDex, card.identity.variantID == priceID,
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
