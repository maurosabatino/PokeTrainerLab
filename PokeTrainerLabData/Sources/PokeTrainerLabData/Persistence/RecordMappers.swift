import Foundation
import PokeTrainerLabDomain

/// Bidirectional mappers between Domain types and persistence records.
///
/// `Codable` round-tripping of compound sub-fields is the key trick: nested
/// types (`PokemonDetails`, `[CardRuleBlock]`, `[CardRuleMark]`) serialise to
/// JSON columns so we don't need a row per attack/ability.
enum RecordMappers {
    private static let encoder: JSONEncoder = {
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        return enc
    }()
    private static let decoder = JSONDecoder()

    // MARK: - Series

    static func record(from series: Series) -> SeriesRecord {
        SeriesRecord(id: series.id, name: series.name, numberOfSet: series.numberOfSet, sortOrder: series.sortOrder)
    }

    static func domain(from record: SeriesRecord) -> Series {
        Series(id: record.id, name: record.name, numberOfSet: record.numberOfSet, sortOrder: record.sortOrder)
    }

    // MARK: - CardSet

    static func record(from set: CardSet) -> CardSetRecord {
        CardSetRecord(
            code: set.code,
            language: set.language.identifier,
            name: set.name,
            abbreviation: set.abbreviation,
            recordsCount: set.recordsCount,
            totalCount: set.totalCount,
            releaseDate: set.releaseDate,
            legalStandard: set.legalStandard,
            legalExpanded: set.legalExpanded,
            resourcePath: set.resourcePath,
            hash: set.hash,
            logoURL: set.logoURL,
            symbolURL: set.symbolURL,
            seriesID: set.seriesID,
            sortOrder: set.sortOrder
        )
    }

    static func domain(from record: CardSetRecord) -> CardSet {
        CardSet(
            id: "\(record.code)_\(record.language)",
            code: record.code,
            name: record.name,
            abbreviation: record.abbreviation,
            language: CardLanguage(identifier: record.language),
            recordsCount: record.recordsCount,
            totalCount: record.totalCount,
            releaseDate: record.releaseDate,
            legalStandard: record.legalStandard,
            legalExpanded: record.legalExpanded,
            resourcePath: record.resourcePath,
            hash: record.hash,
            logoURL: record.logoURL,
            symbolURL: record.symbolURL,
            seriesID: record.seriesID,
            sortOrder: record.sortOrder,
            verifiedBrandingURLs: RecoveredCatalogArtwork.brandingURLs(
                set: record.code, language: CardLanguage(identifier: record.language)
            )
        )
    }

    // MARK: - Card

    static func record(from card: PokemonCard) -> PokemonCardRecord {
        PokemonCardRecord(
            id: card.id,
            language: card.language.identifier,
            setCode: card.setCode,
            setAbbreviation: card.setAbbreviation,
            name: card.name,
            cardType: card.cardType.rawValue,
            regulationMark: card.regulationMark,
            collectorNumberFull: card.collectorNumber.full,
            collectorNumberNumerator: card.collectorNumber.numerator,
            collectorNumberDenominator: card.collectorNumber.denominator,
            collectorNumberNumeric: card.collectorNumber.numeric,
            rarityDesignation: card.rarity?.designation,
            rarityIcon: card.rarity?.icon,
            foilType: card.foil?.type,
            foilMask: card.foil?.mask,
            illustrator: card.illustrator,
            variantID: card.identity.variantID,
            functionalCardID: card.identity.functionalCardID,
            deckLimitID: card.identity.deckLimitID,
            localizedNameKey: card.identity.localizedNameKey,
            archetypeID: card.identity.archetypeID,
            sourceProvider: card.sourceMetadata.provider.rawValue,
            imageFront: card.images.front?.absoluteString,
            imageFoil: card.images.foil?.absoluteString,
            imageEtch: card.images.etch?.absoluteString,
            pokemonDetailsJSON: encodeJSON(card.pokemonDetails),
            trainerDetailsJSON: encodeJSON(card.trainerDetails),
            energyDetailsJSON: encodeJSON(card.energyDetails),
            ruleMarksJSON: encodeJSON(Array(card.ruleIdentity.marks)) ?? "[]",
            rulesJSON: encodeJSON(card.rules) ?? "[]"
        )
    }

    static func domain(from record: PokemonCardRecord) -> PokemonCard {
        PokemonCard(
            id: record.id,
            identity: CardIdentity(
                variantID: record.variantID,
                functionalCardID: record.functionalCardID,
                deckLimitID: record.deckLimitID,
                localizedNameKey: record.localizedNameKey,
                archetypeID: record.archetypeID ?? MalieReprintIndex.effectiveArchetypeID(
                    id: record.id, variantID: record.variantID, setCode: record.setCode,
                    numerator: record.collectorNumberNumerator, deckLimitID: record.deckLimitID,
                    cardType: record.cardType, sourceProvider: record.sourceProvider,
                    language: CardLanguage(identifier: record.language)
                )
            ),
            name: record.name,
            cardType: CardType(rawValue: record.cardType.uppercased()),
            language: CardLanguage(identifier: record.language),
            setCode: record.setCode,
            setAbbreviation: record.setAbbreviation,
            regulationMark: record.regulationMark,
            collectorNumber: CollectorNumber(
                full: record.collectorNumberFull,
                numerator: record.collectorNumberNumerator,
                denominator: record.collectorNumberDenominator,
                numeric: record.collectorNumberNumeric
            ),
            rarity: record.rarityDesignation.map {
                CardRarity(designation: $0, icon: record.rarityIcon)
            },
            illustrator: record.illustrator,
            foil: PrintingFinishCorrections.shared.foil(
                record.foilType.map { CardFoil(type: $0, mask: record.foilMask) },
                provider: CardSourceProvider(rawValue: record.sourceProvider), language: CardLanguage(identifier: record.language),
                setCode: record.setCode, variantID: record.variantID
            ),
            ruleIdentity: CardRuleIdentity(
                marks: Set(decodeJSON([CardRuleMark].self, from: record.ruleMarksJSON) ?? [])
            ),
            sourceMetadata: CardSourceMetadata(
                provider: CardSourceProvider(rawValue: record.sourceProvider) ?? .tcgDex
            ),
            images: RecoveredCatalogArtwork.images(
                upstream: record.imageFront.flatMap(URL.init(string:)),
                provider: CardSourceProvider(rawValue: record.sourceProvider),
                set: record.setCode, number: record.collectorNumberNumerator,
                language: CardLanguage(identifier: record.language), variantID: record.variantID,
                foil: record.imageFoil.flatMap(URL.init(string:)),
                etch: record.imageEtch.flatMap(URL.init(string:))
            ),
            pokemonDetails: record.pokemonDetailsJSON.flatMap { decodeJSON(PokemonDetails.self, from: $0) },
            trainerDetails: record.trainerDetailsJSON.flatMap { decodeJSON(TrainerDetails.self, from: $0) },
            energyDetails: record.energyDetailsJSON.flatMap { decodeJSON(EnergyDetails.self, from: $0) },
            rules: decodeJSON([CardRuleBlock].self, from: record.rulesJSON) ?? []
        )
    }

    static func summary(from record: PokemonCardSummaryRecord) -> CardSummary {
        CardSummary(
            id: record.id,
            identity: CardIdentity(
                variantID: record.variantID,
                functionalCardID: record.functionalCardID,
                deckLimitID: record.deckLimitID,
                localizedNameKey: record.localizedNameKey,
                archetypeID: record.archetypeID ?? MalieReprintIndex.effectiveArchetypeID(
                    id: record.id, variantID: record.variantID, setCode: record.setCode,
                    numerator: record.collectorNumberNumerator, deckLimitID: record.deckLimitID,
                    cardType: record.cardType, sourceProvider: record.sourceProvider,
                    language: CardLanguage(identifier: record.language)
                )
            ),
            name: record.name,
            cardType: CardType(rawValue: record.cardType.uppercased()),
            language: CardLanguage(identifier: record.language),
            setCode: record.setCode,
            setAbbreviation: record.setAbbreviation,
            regulationMark: record.regulationMark,
            collectorNumber: CollectorNumber(
                full: record.collectorNumberFull,
                numerator: record.collectorNumberNumerator,
                denominator: record.collectorNumberDenominator,
                numeric: record.collectorNumberNumeric
            ),
            rarity: record.rarityDesignation.map {
                CardRarity(designation: $0, icon: record.rarityIcon)
            },
            foil: PrintingFinishCorrections.shared.foil(
                record.foilType.map { CardFoil(type: $0, mask: record.foilMask) },
                provider: CardSourceProvider(rawValue: record.sourceProvider), language: CardLanguage(identifier: record.language),
                setCode: record.setCode, variantID: record.variantID
            ),
            illustrator: record.illustrator,
            sourceProvider: CardSourceProvider(rawValue: record.sourceProvider) ?? .tcgDex,
            images: RecoveredCatalogArtwork.images(
                upstream: record.imageFront.flatMap(URL.init(string:)),
                provider: CardSourceProvider(rawValue: record.sourceProvider),
                set: record.setCode, number: record.collectorNumberNumerator,
                language: CardLanguage(identifier: record.language), variantID: record.variantID,
                foil: record.imageFoil.flatMap(URL.init(string:)),
                etch: record.imageEtch.flatMap(URL.init(string:))
            )
        )
    }

    // MARK: - Ownership

    /// `updatedAt` falls back to `now` for values that carry no timestamp
    /// (fresh user edits); sync applies pass the remote timestamp through so
    /// an applied record never looks newer than it is.
    static func record(from ownership: CardOwnership, now: Date = Date()) -> CardOwnershipRecord {
        CardOwnershipRecord(
            variantID: ownership.variantID,
            copiesCount: ownership.copiesCount,
            copiesByLanguageJSON: encodeJSON(ownership.copiesByLanguage) ?? "{}",
            updatedAt: ownership.updatedAt ?? now
        )
    }

    static func domain(from record: CardOwnershipRecord) -> CardOwnership {
        CardOwnership(
            variantID: record.variantID,
            copiesCount: record.copiesCount,
            copiesByLanguage: decodeJSON(
                [String: Int].self, from: record.copiesByLanguageJSON
            ) ?? [:],
            updatedAt: record.updatedAt
        )
    }

    // MARK: - Pricing

    static func record(from pricing: CardPricing) -> CardPricingRecord {
        CardPricingRecord(
            variantID: pricing.variantID,
            language: pricing.language.identifier,
            sourceProvider: pricing.sourceProvider.rawValue,
            refreshedAt: pricing.refreshedAt,
            entriesJSON: encodeJSON(pricing.entries) ?? "[]",
            cardmarketProductIDsJSON: pricing.cardmarketIdentityUnverified == true
                ? encodeJSON(CardmarketIdentityState.unverified) : encodeJSON(pricing.cardmarketProductIDsByPrinting),
            cardTraderBlueprintIDsJSON: encodeJSON(pricing.cardTraderBlueprintIDsByPrinting)
        )
    }

    static func domain(from record: CardPricingRecord) -> CardPricing {
        // A historical cache encoded both providers inside the Cardmarket
        // column. Modern columns are independent; an explicit empty map is
        // authoritative and must not be replaced with a legacy map.
        let identityState = record.cardmarketProductIDsJSON.flatMap {
            decodeJSON(CardmarketIdentityState.self, from: $0)
        }
        let flatCardmarket = record.cardmarketProductIDsJSON.flatMap {
            decodeJSON([String: Int].self, from: $0)
        }
        let legacy = flatCardmarket == nil ? record.cardmarketProductIDsJSON.flatMap {
            decodeJSON(LegacyMarketplaceIDs.self, from: $0)
        } : nil
        let flatCardTrader = record.cardTraderBlueprintIDsJSON.flatMap {
            decodeJSON([String: Int].self, from: $0)
        }
        let pricing = CardPricing(
            variantID: record.variantID,
            language: CardLanguage(identifier: record.language),
            sourceProvider: CardSourceProvider(rawValue: record.sourceProvider) ?? .tcgDex,
            refreshedAt: record.refreshedAt,
            entries: decodeJSON([CardPriceEntry].self, from: record.entriesJSON) ?? [],
            cardmarketProductIDsByPrinting: flatCardmarket ?? legacy?.cardmarket
                ?? record.cardmarketProductIDsJSON.map { _ in [:] },
            cardTraderBlueprintIDsByPrinting: flatCardTrader ?? legacy?.cardTrader
                ?? record.cardTraderBlueprintIDsJSON.map { _ in [:] }
        )
        return identityState == .unverified ? CardmarketPrintingSafety.quarantine(pricing) : pricing
    }

    // An explicit JSON string state cannot be mistaken for a product ID
    // dictionary by either current or older decoders. No schema change.
    private enum CardmarketIdentityState: String, Codable {
        case unverified = "unverified-printing"
    }

    private struct LegacyMarketplaceIDs: Decodable {
        let cardmarket: [String: Int]?
        let cardTrader: [String: Int]?

        private enum CodingKeys: String, CodingKey {
            case cardmarket, cardTrader
        }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            // Decode each provider atomically; an invalid provider must not
            // discard the other provider or turn into a guessed product ID.
            cardmarket = try? values.decode([String: Int].self, forKey: .cardmarket)
            cardTrader = try? values.decode([String: Int].self, forKey: .cardTrader)
        }
    }

    // MARK: - JSON helpers

    private static func encodeJSON<T: Encodable>(_ value: T?) -> String? {
        guard let value, let data = try? encoder.encode(value),
              let string = String(data: data, encoding: .utf8) else { return nil }
        return string
    }

    private static func decodeJSON<T: Decodable>(_ type: T.Type, from json: String) -> T? {
        guard let data = json.data(using: .utf8) else { return nil }
        return try? decoder.decode(type, from: data)
    }
}
