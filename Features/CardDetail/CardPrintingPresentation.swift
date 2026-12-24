import Foundation
import PokeTrainerLabDomain

/// User-facing descriptions of a catalog record. Rarity, observed finish
/// and physical identity are independent: none of these methods assert that
/// a second printing exists or that two records are interchangeable.
enum CardPrintingPresentation {
    static func rarityLabel(for card: PokemonCard) -> String? {
        guard let rarity = card.rarity else { return nil }
        let key = token(rarity.designation)
        return standardRarity(key) ?? specialistRarity(key) ?? historicalRarity(key)
    }

    enum RaritySymbol: Equatable {
        case circle, diamond, star, doubleStar, silverStars, goldStar, doubleGoldStar
        case tripleGoldStar, aceSpecStar, megaHyper, megaAttack
    }

    /// Modern international checklist legend (Scarlet & Violet and Mega
    /// Evolution). Physical rarity symbols are independent of foil finish.
    /// No Western symbols are guessed for Japanese/Asian or older labels.
    /// Sources: Pokémon International, PAL/PBL/DRI/TEF/ASC checklist legends:
    /// https://assets.pokemon.com/assets/cms2/pdf/trading-card-game/checklist/pal_web_cardlist_en.pdf
    /// https://www.pokemon.com/static-assets/content-assets/cms2/pdf/trading-card-game/checklist/pbl_web_cardlist_en.pdf
    /// https://www.pokemon.com/static-assets/content-assets/cms2/pdf/trading-card-game/checklist/dri_web_cardlist_en.pdf
    /// https://www.pokemon.com/static-assets/content-assets/cms2/pdf/trading-card-game/checklist/tef_web_cardlist_en.pdf
    /// https://www.pokemon.com/static-assets/content-assets/cms2-it-it/pdf/trading-card-game/checklist/asc_web_cardlist_it.pdf
    static func raritySymbol(for card: PokemonCard) -> RaritySymbol? {
        guard card.language.isInternationalDeckLanguage,
              let rarity = card.rarity else { return nil }
        let set = card.setCode.lowercased()
        let isSVExpansion = set.hasPrefix("sv") && set.dropFirst(2).first?.isNumber == true
        let isMEExpansion = set.hasPrefix("me") && set.dropFirst(2).first?.isNumber == true
        guard isSVExpansion || isMEExpansion else { return nil }
        // Black Star promos and unfamiliar provider designations keep their
        // text instead of being assigned a speculative geometric symbol.
        switch token(rarity.designation) {
        case "common", "comune": return .circle
        case "uncommon", "non-comune": return .diamond
        case "rare", "rara", "rare-holo", "holo-rare", "rara-olo", "rara-olografica", "olografica-rara": return .star
        case "double-rare", "rara-doppia": return .doubleStar
        case "ultra-rare", "ultrarara", "rara-ultra", "full-art-rare": return .silverStars
        case "illustration-rare", "rara-illustrazione": return .goldStar
        case "special-illustration-rare", "rara-illustrazione-speciale": return .doubleGoldStar
        case "hyper-rare", "rara-iper": return isSVExpansion ? .tripleGoldStar : nil
        case "ace-spec-rare", "rara-asso-tattico": return isSVExpansion ? .aceSpecStar : nil
        case "mega-hyper-rare", "mega-iper-raro", "rara-iper-mega": return isMEExpansion ? .megaHyper : nil
        case "mega-attack-rare", "rara-attacco-mega": return isMEExpansion ? .megaAttack : nil
        default: return nil
        }
    }

    private static func standardRarity(_ key: String) -> String? {
        switch key {
        case "common", "comune":
            return String(localized: "printing.presentation.rarity.common")
        case "uncommon", "non-comune":
            return String(localized: "printing.presentation.rarity.uncommon")
        case "rare", "rara", "rare-holo", "holo-rare", "rara-olo", "rara-olografica", "olografica-rara":
            return String(localized: "printing.presentation.rarity.rare")
        case "double-rare", "rara-doppia":
            return String(localized: "printing.presentation.rarity.double")
        case "illustration-rare", "rara-illustrazione":
            return String(localized: "printing.presentation.rarity.illustration")
        case "special-illustration-rare", "rara-illustrazione-speciale", "sar":
            return String(localized: "printing.presentation.rarity.specialIllustration")
        case "hyper-rare", "rara-iper":
            return String(localized: "printing.presentation.rarity.hyper")
        case "mega-hyper-rare", "mega-iper-raro", "rara-iper-mega":
            return String(localized: "printing.presentation.rarity.megaHyper")
        case "mega-attack-rare", "rara-attacco-mega":
            return String(localized: "printing.presentation.rarity.megaAttack")
        case "ultra-rare", "ultrarara", "rara-ultra", "full-art-rare":
            return String(localized: "printing.presentation.rarity.ultra")
        case "secret-rare", "rare-secret", "segreto-rara", "rara-segreta":
            return String(localized: "printing.presentation.rarity.secret")
        case "promo", "promotion", "promozionale":
            return String(localized: "printing.presentation.rarity.promo")
        default: return nil
        }
    }

    private static func specialistRarity(_ key: String) -> String? {
        switch key {
        case "ace-spec-rare", "rara-asso-tattico":
            return String(localized: "printing.presentation.rarity.ace")
        case "pikachu-rare", "rara-pikachu":
            return String(localized: "printing.presentation.rarity.pikachu")
        case "rgb-rare", "rara-rgb":
            return String(localized: "printing.presentation.rarity.rgb")
        case "futuristic-rare", "rara-futuristica":
            return String(localized: "printing.presentation.rarity.futuristic")
        case "shiny-rare", "rare-shiny", "rara-cromatica":
            return String(localized: "printing.presentation.rarity.shiny")
        case "shiny-ultra-rare", "rare-shiny-gx", "rara-ultra-cromatica":
            return String(localized: "printing.presentation.rarity.shinyUltra")
        case "radiant-rare", "rara-radiante":
            return String(localized: "printing.presentation.rarity.radiant")
        case "amazing-rare", "rare-amazing", "rara-stupenda":
            return String(localized: "printing.presentation.rarity.amazing")
        case "legendary", "rare-legend", "leggendaria":
            return String(localized: "printing.presentation.rarity.legendary")
        case "trainer-gallery-rare-holo", "trainer-gallery-rare":
            return String(localized: "printing.presentation.rarity.gallery")
        default: return nil
        }
    }

    private static func historicalRarity(_ key: String) -> String? {
        // The source sometimes combines historic rarity and finish.
        let prefixes = ["rare-holo-", "holo-rare-", "olografica-rara-"]
        guard prefixes.contains(where: key.hasPrefix) else { return nil }
        return String(localized: "printing.presentation.rarity.rare")
    }

    /// Does not infer foil status from rarity or generate a variant. For
    /// unknown/unavailable source fields omit the finish rather than
    /// representing it as known non-foil.
    static func finishLabel(for card: PokemonCard) -> String? {
        finishLabel(for: CardSummary(card: card))
    }

    static func finishLabel(for card: CardSummary) -> String? {
        guard let foil = card.foil else { return nil }
        let parts = foil.type.split(separator: "+").map { token(String($0)) }
        guard let base = parts.first else { return nil }

        let anniversaryStamp = parts.contains("stamp-30th-anniversary") || parts.contains("stamp-30th")
        // Publisher checklist calls the main 30th set's stamped standard
        // physical printing foil. Some TCGDex records still use "normal"
        // for its legacy primary descriptor; fix the DISPLAY only.
        let officialStampedStandard = card.sourceProvider == .tcgDex
            && card.setCode.lowercased() == "30th"
            && !card.identity.variantID.contains("__")
            && base == "normal" && anniversaryStamp
        let primary: String?
        if foil.isReverse || base == "reverse" || base == "reverse-holo" {
            primary = String(localized: "my_collection.filter.finish.reverse")
        } else if foil.isEtched || base == "etched" {
            primary = String(localized: "printing.presentation.finish.etched")
        } else if officialStampedStandard || isHolographic(base) {
            primary = String(localized: "printing.presentation.finish.holographic")
        } else if base == "normal" || base == "regular" || base == "non-foil" {
            primary = String(localized: "my_collection.filter.finish.regular")
        } else {
            primary = nil
        }

        var qualifiers = parts.dropFirst().compactMap(qualifierLabel)
        if base == "stamped" && qualifiers.isEmpty {
            qualifiers = [String(localized: "printing.presentation.finish.stamped")]
        }
        let values = [primary].compactMap { $0 } + qualifiers
        var recorded = Set<String>()
        let unique = values.filter { recorded.insert($0).inserted }
        return unique.isEmpty ? nil : unique.joined(separator: " · ")
    }

    static func identifier(for card: PokemonCard, short: Bool = false) -> String {
        let set = card.setAbbreviation.isEmpty ? card.setCode.uppercased() : card.setAbbreviation
        let number = short ? card.collectorNumber.numerator : card.collectorNumber.full
        return [set, number].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// Rarity is the first qualifier when comparing different set numbers.
    /// Use finish as a qualifier only where physical records share a slot.
    static func railSubtitle(for card: PokemonCard, among printings: [PokemonCard]) -> String? {
        let identity = CardPrintingIdentity(card: card)
        let siblings = printings.filter { CardPrintingIdentity(card: $0) == identity }
        guard siblings.contains(where: { $0.identity.variantID != card.identity.variantID }) else {
            return rarityLabel(for: card)
        }
        func siblingLabel(_ sibling: PokemonCard) -> String? {
            finishLabel(for: sibling) ?? (
                sibling.foil == nil ? String(localized: "my_collection.filter.finish.regular") : nil
            )
        }
        let finish = siblingLabel(card)
        if let finish, siblings.filter({ siblingLabel($0) == finish }).count == 1 { return finish }
        let ordinal = (siblings.firstIndex { $0.identity.variantID == card.identity.variantID } ?? 0) + 1
        let printing = String(localized: "printing.presentation.printing")
        return [finish, "\(printing) \(ordinal.formatted())"].compactMap { $0 }.joined(separator: " · ")
    }

    static func railTitle(for card: PokemonCard, among printings: [PokemonCard]) -> String {
        [identifier(for: card), railSubtitle(for: card, among: printings)]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    private static func token(_ value: String) -> String {
        value.normalizedForSearch
            .split(whereSeparator: { $0 == "-" || $0 == "_" || $0.isWhitespace })
            .joined(separator: "-")
    }

    private static func isHolographic(_ value: String) -> Bool {
        ["holo", "holofoil", "holo-rare", "holo-rare-v", "holo-rare-vmax", "holo-rare-vstar",
         "basic-holo", "radiant-holo", "ace-foil", "holographic"].contains(value)
    }

    private static func qualifierLabel(_ value: String) -> String? {
        stampLabel(value) ?? patternLabel(value)
    }

    private static func stampLabel(_ value: String) -> String? {
        switch value {
        case "stamp-30th-anniversary", "stamp-30th":
            return String(localized: "printing.presentation.finish.anniversaryStamp")
        case "stamp-1st-edition":
            return String(localized: "printing.presentation.finish.firstEdition")
        case "stamp-set-logo":
            return String(localized: "printing.presentation.finish.setStamp")
        case "stamp-staff":
            return String(localized: "printing.presentation.finish.staffStamp")
        default:
            return value.hasPrefix("stamp-") ? String(localized: "printing.presentation.finish.stamped") : nil
        }
    }

    private static func patternLabel(_ value: String) -> String? {
        switch value {
        case "foil-cosmos":
            return "Cosmos"
        case "foil-pokeball":
            return "Poké Ball"
        case "foil-masterball":
            return "Master Ball"
        case "foil-duskball":
            return "Dusk Ball"
        case "foil-quickball":
            return "Quick Ball"
        case "foil-loveball":
            return "Love Ball"
        case "foil-friendball":
            return "Friend Ball"
        case "foil-team-rocket":
            return "Team Rocket"
        case "foil-energy":
            return String(localized: "card_type_energy")
        case "foil-rainbow":
            return String(localized: "printing.presentation.finish.rainbow")
        case "foil-gold":
            return String(localized: "printing.presentation.finish.gold")
        case "size-jumbo":
            return "Jumbo"
        default:
            return value.hasPrefix("foil-") ? String(localized: "printing.presentation.finish.pattern") : nil
        }
    }
}
