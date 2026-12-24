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
        let result = CardPricing(
            variantID: baseVariantID,
            language: language,
            sourceProvider: .tcgDex,
            refreshedAt: refreshedAt,
            entries: entries,
            cardmarketProductIDsByPrinting: productIDs,
            cardTraderBlueprintIDsByPrinting: blueprintIDs
        )
        return cardmarketIdentityUnverified(englishDetail) ? CardmarketPrintingSafety.quarantine(result) : result
    }

    /// Evidence refers to the same Cardmarket product, not just a label
    /// supplied by TCGdex. If the ordinary reverse and a named stamp
    /// receive contradictory standard/reverse price buckets, withhold the
    /// Cardmarket association rather than guessing that IDs were swapped.
    static func cardmarketIdentityUnverified(_ detail: TCGDexCardDetailDTO) -> Bool {
        let variants = detail.variantsDetailed ?? []
        func isNamedStamp(_ row: TCGDexVariantDetailDTO) -> Bool {
            (row.stamp ?? []).contains { !$0.isEmpty && $0 != "1st-edition" }
        }
        let named = variants.filter(isNamedStamp)
        guard !named.isEmpty, variants.contains(where: { !isNamedStamp($0) }) else { return false }
        if let prices = detail.pricing?.cardmarket,
           CardmarketPrintingSafety.hasSuspectAggregate(mapCardmarketPricing(prices)) {
            return true
        }
        func hasReversePrices(_ dto: TCGDexCardmarketPricingDTO) -> Bool {
            [dto.lowHolo, dto.trendHolo, dto.averageHolo, dto.average1Holo,
             dto.average7Holo, dto.average30Holo].contains {
                guard let value = $0 else { return false }
                return value.isFinite && value > 0
            }
        }
        let ordinaryReverse = variants.filter {
            $0.type == "reverse" && ($0.stamp ?? []).isEmpty
                && $0.subtype?.nonEmpty == nil && $0.foil?.nonEmpty == nil
        }
        return ordinaryReverse.contains { reverse in
            guard let price = reverse.pricing?.cardmarket,
                  let id = price.idProduct, id > 0,
                  reverse.cardmarketIDSources == [id],
                  !hasReversePrices(price) else { return false }
            return named.contains { stamp in
                guard let stampPrice = stamp.pricing?.cardmarket,
                      let stampID = stampPrice.idProduct, stampID > 0, stampID != id,
                      stamp.cardmarketIDSources == [stampID], hasReversePrices(stampPrice),
                      variants.filter({ $0.cardmarketIDSources.contains(stampID) }).allSatisfy({
                          isNamedStamp($0) && $0.type != "reverse"
                      }) else { return false }
                return true
            }
        }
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
