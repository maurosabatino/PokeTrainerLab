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
        // Japanese cards exist only in the ja catalog; pricing detail
        // must route there instead of the English canonical copy.
        let canonical: CardLanguage = language == .japanese ? .japanese : .english
        guard let url = endpoints.cardDetailURL(language: canonical, cardID: cardID) else {
            throw CardDataSourceError.unsupportedLanguage(canonical)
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
