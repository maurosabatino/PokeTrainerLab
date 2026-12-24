import Foundation
import PokeTrainerLabDomain

extension TCGDexMapper {
    static func mapPricing(
        englishDetail: TCGDexCardDetailDTO,
        language: CardLanguage
    ) -> CardPricing? {
        guard let baseID = englishDetail.id?.nonEmpty else { return nil }
        let baseVariantID = "\(baseID)_\(language.identifier)"
        let productIDs = cardmarketProductIDsByPrinting(englishDetail, baseVariantID: baseVariantID)
        let blueprintIDs = cardTraderBlueprintIDsByPrinting(englishDetail, baseVariantID: baseVariantID)
        let pricing = englishDetail.pricing

        var entries: [CardPriceEntry] = []
        if let cardmarket = pricing?.cardmarket {
            entries.append(contentsOf: mapCardmarketPricing(cardmarket))
        }
        if let tcgPlayer = pricing?.tcgplayer {
            entries.append(contentsOf: mapTCGPlayerPricing(tcgPlayer))
        }
        guard !entries.isEmpty || productIDs != nil || blueprintIDs != nil else { return nil }

        let refreshedAt = entries.compactMap(\.updatedAt).max()
        return CardPricing(
            variantID: baseVariantID,
            language: language,
            sourceProvider: .tcgDex,
            refreshedAt: refreshedAt,
            entries: entries,
            cardmarketProductIDsByPrinting: productIDs,
            cardTraderBlueprintIDsByPrinting: blueprintIDs
        )
    }

    static func mapCardmarketPricing(_ dto: TCGDexCardmarketPricingDTO) -> [CardPriceEntry] {
        let currency = dto.unit?.nonEmpty ?? "EUR"
        var entries: [CardPriceEntry] = []
        if [dto.average, dto.low, dto.trend, dto.average1, dto.average7, dto.average30].contains(where: { $0 != nil }) {
            entries.append(CardPriceEntry(
                market: .cardmarket,
                currencyCode: currency,
                productID: dto.idProduct.map(String.init),
                updatedAt: dto.updated?.nonEmpty,
                low: dto.low,
                average: dto.average,
                trend: dto.trend,
                average1: dto.average1,
                average7: dto.average7,
                average30: dto.average30
            ))
        }
        if [dto.averageHolo, dto.lowHolo, dto.trendHolo, dto.average1Holo, dto.average7Holo, dto.average30Holo]
            .contains(where: { $0 != nil }) {
            entries.append(CardPriceEntry(
                market: .cardmarket,
                currencyCode: currency,
                productID: dto.idProduct.map(String.init),
                variant: "holo",
                updatedAt: dto.updated?.nonEmpty,
                low: dto.lowHolo,
                average: dto.averageHolo,
                trend: dto.trendHolo,
                average1: dto.average1Holo,
                average7: dto.average7Holo,
                average30: dto.average30Holo
            ))
        }
        return entries
    }

    static func mapTCGPlayerPricing(_ dto: TCGDexTCGPlayerPricingDTO) -> [CardPriceEntry] {
        let currency = dto.unit?.nonEmpty ?? "USD"
        return dto.variants
            .sorted { $0.key.localizedStandardCompare($1.key) == .orderedAscending }
            .map { variant, price in
                CardPriceEntry(
                    market: .tcgPlayer,
                    currencyCode: currency,
                    productID: price.productID.map(String.init),
                    variant: variant,
                    updatedAt: dto.updated?.nonEmpty,
                    low: price.lowPrice,
                    mid: price.midPrice,
                    high: price.highPrice,
                    marketPrice: price.marketPrice,
                    directLow: price.directLowPrice
                )
            }
    }
}

private extension String {
    var nonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
