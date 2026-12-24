import Foundation

/// Marketplace snapshots refer to the English printing, independently of collection language.
public protocol CardPricingProvider: Sendable {
    func cachedPricing(cardID: String, language: CardLanguage) async throws -> CardPricing?
    /// Results keyed by the original watch item variant ID.
    func cachedPricing(for items: [PriceWatchItem]) async throws -> [String: CardPricing]
    func refreshPricing(cardID: String, language: CardLanguage) async throws -> CardPricing?
}

public extension CardPricingProvider {
    func cachedPricing(for items: [PriceWatchItem]) async throws -> [String: CardPricing] {
        var result: [String: CardPricing] = [:]
        for item in items where item.hasStoredPricingSource {
            try Task.checkCancellation()
            result[item.variantID] = try await cachedPricing(
                cardID: item.pricingRemoteID, language: item.language
            )
        }
        return result
    }
}
