import Foundation

/// Marketplace snapshots refer to the English printing, independently of collection language.
public protocol CardPricingProvider: Sendable {
    func cachedPricing(cardID: String, language: CardLanguage) async throws -> CardPricing?
    func refreshPricing(cardID: String, language: CardLanguage) async throws -> CardPricing?
}
