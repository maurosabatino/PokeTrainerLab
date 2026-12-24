import Foundation

/// Read-only projection of provider price buckets onto physical catalog
/// printings. Raw provider records and historical observations remain intact.
/// Cardmarket's "holo" bucket describes the reverse-holo attribute, not
/// the rarity of the ordinary product. See Cardmarket's "Finding and
/// Listing Pokémon Cards" guide and TCGdex's Card object reference.
public struct CardMarketPrintingProjection: Sendable {
    private let variants: [PokemonCard]
    private let base: PokemonCard?
    private let baseID: String
    private let language: CardLanguage

    public init(card: PokemonCard, variants: [PokemonCard]) {
        let identity = CardPrintingIdentity(card: card)
        var seen = Set<String>()
        let verifiedVariants = ([card] + variants).filter {
            CardPrintingIdentity(card: $0) == identity
                && seen.insert($0.identity.variantID).inserted
        }
        self.variants = verifiedVariants
        language = card.language
        let expected = "\(card.setCode)-\(card.collectorNumber.numerator)_\(card.language.identifier)"
        baseID = expected
        base = verifiedVariants.first {
            $0.id == expected && $0.identity.variantID == expected && $0.sourceMetadata.provider == .tcgDex
        }
    }

    public struct Row: Hashable, Sendable, Identifiable {
        public let card: PokemonCard
        public let entry: CardPriceEntry
        public var id: String {
            "\(card.identity.variantID)|\(entry.market.rawValue)|\(entry.currencyCode.uppercased())"
        }
    }

    public func rows(from pricing: CardPricing?, selection: MarketplaceCatalogSelection) -> [Row] {
        guard let pricing, pricing.variantID == baseID, pricing.language == language,
              pricing.sourceProvider == .tcgDex, base != nil else { return [] }
        let safePricing = Self.unverifiedAggregate(pricing, variants: variants)
            ? CardmarketPrintingSafety.quarantine(pricing) : pricing
        var result: [String: Row] = [:]
        for entry in safePricing.entries {
            guard entry.market != .cardmarket || selection.isCardmarketEnabled,
                  Self.usableMetrics(entry) > 0,
                  let card = resolve(market: entry.market, label: entry.variant) else { continue }
            if entry.market == .cardmarket, let map = safePricing.cardmarketProductIDsByPrinting {
                guard let confirmed = map[card.identity.variantID], confirmed > 0,
                      let rawProduct = entry.productID, Int(rawProduct) == confirmed else { continue }
            }
            let row = Row(card: card, entry: entry)
            if let old = result[row.id] {
                // Alias labels for a single physical printing are one row.
                // Keep one actual provider record (never synthesize metrics).
                let oldRank = (old.entry.updatedAt ?? "", Self.usableMetrics(old.entry), old.entry.variant ?? "")
                let newRank = (entry.updatedAt ?? "", Self.usableMetrics(entry), entry.variant ?? "")
                if newRank <= oldRank { continue }
            }
            result[row.id] = row
        }
        return result.values.sorted {
            ($0.card.identity.variantID, $0.entry.market.rawValue, $0.entry.currencyCode)
                < ($1.card.identity.variantID, $1.entry.market.rawValue, $1.entry.currencyCode)
        }
    }

    private static func unverifiedAggregate(_ pricing: CardPricing, variants: [PokemonCard]) -> Bool {
        CardmarketPrintingSafety.hasSuspectAggregate(pricing.entries)
            && variants.contains {
                $0.sourceMetadata.provider == .tcgDex
                    && CardmarketPrintingSafety.isNamedPromoSibling($0.identity.variantID, baseID: pricing.variantID)
            }
    }

    /// Normalize historical provider buckets into the matching physical
    /// printing only for presentation. Distinct currencies, languages and
    /// conditions remain distinct series even for the same provider.
    public func history(
        from snapshots: [PriceSnapshot],
        selection: MarketplaceCatalogSelection,
        pricing: CardPricing? = nil
    ) -> [PriceSnapshot] {
        let suppressCardmarket = pricing.map {
            $0.variantID == baseID && $0.language == language && $0.sourceProvider == .tcgDex
                && ($0.cardmarketIdentityUnverified == true || Self.unverifiedAggregate($0, variants: variants))
        } ?? variants.contains {
            // While a mixed named-stamp group has no current pricing
            // evidence, an old unscoped CM history is not safe to show.
            $0.sourceMetadata.provider == .tcgDex
                && CardmarketPrintingSafety.isNamedPromoSibling($0.identity.variantID, baseID: baseID)
        }
        var result: [String: PriceSnapshot] = [:]
        for snapshot in snapshots {
            guard Self.positive(snapshot.amount) != nil else { continue }
            let card: PokemonCard
            switch snapshot.source {
            case .cardTraderZero:
                guard selection.isCardTraderEnabled, let exact = variants.first(where: {
                    $0.identity.variantID == snapshot.variantID
                }) else { continue }
                card = exact
            case .tcgdexCardmarket, .tcgdexTCGplayer:
                guard snapshot.source != .tcgdexCardmarket
                        || (selection.isCardmarketEnabled && !suppressCardmarket),
                      snapshot.variantID == baseID,
                      snapshot.languageCode == language.identifier,
                      let match = resolve(
                        market: snapshot.source == .tcgdexCardmarket ? .cardmarket : .tcgPlayer,
                        label: snapshot.variantLabel
                      ) else { continue }
                card = match
            }
            // Scope/condition are recorded independently; all aliases for
            // the same real finish share one series, not one fake variant.
            let day = Int(snapshot.capturedAt.timeIntervalSince1970 / 86_400)
            let key = [card.identity.variantID, snapshot.source.rawValue,
                       snapshot.currencyCode.uppercased(), snapshot.languageCode ?? "",
                       snapshot.condition ?? "", String(day)].joined(separator: "|")
            let normalized = PriceSnapshot(
                id: key, variantID: card.identity.variantID, source: snapshot.source,
                amount: snapshot.amount, currencyCode: snapshot.currencyCode.uppercased(),
                capturedAt: snapshot.capturedAt, sourceUpdatedAt: snapshot.sourceUpdatedAt,
                languageCode: snapshot.languageCode, condition: snapshot.condition
            )
            if let old = result[key],
               (old.capturedAt, old.sourceUpdatedAt ?? .distantPast) >=
                (normalized.capturedAt, normalized.sourceUpdatedAt ?? .distantPast) { continue }
            result[key] = normalized
        }
        return result.values.sorted { ($0.capturedAt, $0.id) < ($1.capturedAt, $1.id) }
    }

    private func resolve(market: CardPriceMarket, label: String?) -> PokemonCard? {
        guard let base else { return nil }
        let raw = Self.token(label ?? "")
        switch market {
        case .cardmarket:
            if raw.isEmpty || raw == "normal" || raw == "standard" { return base }
            // Cardmarket's foil price bucket denotes the separately
            // selectable reverse attribute. Never assign to a named/stamped
            // parallel or to an intrinsically holographic illustration.
            guard ["holo", "reverse", "reverseholo", "reverseholofoil"].contains(raw) else { return nil }
            return unique { Self.finish($0) == .reverse && $0.identity.variantID != baseID }
        case .tcgPlayer:
            switch raw {
            case "normal", "nonfoil": return unique { Self.finish($0) == .regular }
            case "holo", "holofoil": return unique { Self.finish($0) == .holo }
            case "reverse", "reverseholo", "reverseholofoil": return unique { Self.finish($0) == .reverse }
            case "1steditionnormal", "firsteditionnormal": return unique { Self.finish($0) == .firstEditionRegular }
            case "1steditionholofoil", "firsteditionholofoil": return unique { Self.finish($0) == .firstEditionHolo }
            case "":
                // Legacy records identify the base but lack a finish bucket.
                return variants.count == 1 ? base : nil
            default: return nil
            }
        }
    }

    private func unique(where predicate: (PokemonCard) -> Bool) -> PokemonCard? {
        let matches = variants.filter {
            $0.sourceMetadata.provider == .tcgDex
                && $0.id == $0.identity.variantID
                && ($0.identity.variantID == baseID || $0.identity.variantID.hasPrefix(baseID + "__"))
                && predicate($0)
        }
        return matches.count == 1 ? matches.first : nil
    }

    private enum Finish { case regular, holo, reverse, firstEditionRegular, firstEditionHolo, other }

    private static func finish(_ card: PokemonCard) -> Finish {
        guard let foil = card.foil else { return .regular }
        let parts = foil.type.split(separator: "+").map { token(String($0)) }
        guard let head = parts.first else { return .other }
        let isFirstEdition = parts.count == 2 && parts[1] == "stamp1stedition"
        guard parts.count == 1 || isFirstEdition else { return .other }
        if ["normal", "regular", "nonfoil"].contains(head) {
            return isFirstEdition ? .firstEditionRegular : .regular
        }
        if ["holo", "holofoil", "holographic"].contains(head) {
            return isFirstEdition ? .firstEditionHolo : .holo
        }
        if !isFirstEdition, ["reverse", "reverseholo", "reverseholofoil"].contains(head) {
            return .reverse
        }
        return .other
    }

    private static func token(_ value: String) -> String {
        value.normalizedForSearch.filter { $0.isLetter || $0.isNumber }
    }

    public static func positive(_ value: Double?) -> Double? {
        guard let value, value.isFinite && value > 0 else { return nil }
        return value
    }

    private static func usableMetrics(_ entry: CardPriceEntry) -> Int {
        [entry.low, entry.mid, entry.high, entry.average, entry.trend, entry.marketPrice,
         entry.directLow, entry.average1, entry.average7, entry.average30].compactMap(positive).count
    }
}
