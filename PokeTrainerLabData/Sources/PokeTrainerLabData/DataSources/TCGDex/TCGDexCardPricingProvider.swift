import Foundation
import PokeTrainerLabDomain

/// Refreshes just one card without downloading its entire expansion.
public actor TCGDexCardPricingProvider: CardPricingProvider {
    private let repository: CardPricingRepository
    private let httpClient: HTTPDataClient
    private let endpoints: TCGDexEndpointBuilder

    public init(repository: CardPricingRepository, httpClient: HTTPDataClient = URLSessionHTTPDataClient(), baseURL: URL? = nil) {
        self.repository = repository
        self.httpClient = httpClient
        endpoints = TCGDexEndpointBuilder(baseURL: baseURL ?? TCGDexEndpointBuilder.defaultBaseURL)
    }

    public func cachedPricing(cardID: String, language: CardLanguage) async throws -> CardPricing? {
        try await repository.pricing(for: "\(cardID)_\(language.identifier)")
    }

    public func refreshPricing(cardID: String, language: CardLanguage) async throws -> CardPricing? {
        guard let url = endpoints.cardDetailURL(language: .english, cardID: cardID) else {
            throw CardDataSourceError.unsupportedLanguage(.english)
        }
        let data = try await httpClient.data(from: url)
        try Task.checkCancellation()
        let detail = try JSONDecoder().decode(TCGDexCardDetailDTO.self, from: data)
        let pricing = TCGDexMapper.mapPricing(englishDetail: detail, language: language)
        if let pricing {
            try await repository.save([pricing])
        }
        return pricing
    }
}
