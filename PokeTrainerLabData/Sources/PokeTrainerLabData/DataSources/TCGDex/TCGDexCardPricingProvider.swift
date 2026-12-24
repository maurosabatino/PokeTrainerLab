import Foundation
import PokeTrainerLabDomain

/// Refreshes just one card without downloading its entire expansion.
public actor TCGDexCardPricingProvider: CardPricingProvider, CardTraderIdentityProviding {
    private let repository: CardPricingRepository
    private let httpClient: HTTPDataClient
    private let endpoints: TCGDexEndpointBuilder
    // Metadata only for cards explicitly opened/refreshed, not the catalog.
    private var recentDetails: [String: (detail: TCGDexCardDetailDTO, loadedAt: Date)] = [:]
    private static let detailTTL: TimeInterval = 60 * 60
    private static let recentDetailLimit = 64

    public init(repository: CardPricingRepository, httpClient: HTTPDataClient = URLSessionHTTPDataClient(), baseURL: URL? = nil) {
        self.repository = repository
        self.httpClient = httpClient
        endpoints = TCGDexEndpointBuilder(baseURL: baseURL ?? TCGDexEndpointBuilder.defaultBaseURL)
    }

    public func cachedPricing(cardID: String, language: CardLanguage) async throws -> CardPricing? {
        try await repository.pricing(for: "\(cardID)_\(language.identifier)")
    }

    public func cachedPricing(for items: [PriceWatchItem]) async throws -> [String: CardPricing] {
        let lookups = items.filter(\.hasStoredPricingSource).map {
            (variantID: $0.variantID, priceID: "\($0.pricingRemoteID)_\($0.language.identifier)")
        }
        let prices = try await repository.pricing(variantIDs: lookups.map { $0.priceID })
        let byPriceID = Dictionary(prices.map { ($0.variantID, $0) }, uniquingKeysWith: { first, _ in first })
        var result: [String: CardPricing] = [:]
        for lookup in lookups {
            result[lookup.variantID] = byPriceID[lookup.priceID]
        }
        return result
    }

    public func refreshPricing(cardID: String, language: CardLanguage) async throws -> CardPricing? {
        // Japanese cards exist only in the ja catalog; pricing detail
        // must route there instead of the English canonical copy.
        let canonical: CardLanguage = language == .japanese ? .japanese : .english
        let detail = try await fetchDetail(cardID: cardID, canonical: canonical)
        let pricing = TCGDexMapper.mapPricing(englishDetail: detail, language: language)
        if let pricing {
            try await repository.save([pricing])
            // Warm and fresh results traverse the same repository guard:
            // a legacy/local catalog can know a named parallel that the
            // latest provider response has temporarily omitted.
            return try await repository.pricing(for: pricing.variantID)
        }
        return nil
    }

    public func cardTraderEvidence(for reference: CardTraderCardReference) async throws -> CardTraderMappingEvidence? {
        guard let base = reference.tcgDexBaseVariantID, let remoteID = reference.tcgDexRemoteID,
              let language = reference.language, language == .japanese || language.isInternationalDeckLanguage else { return nil }
        let cached = try? await repository.pricing(for: base)
        let verified = cached.flatMap { value in
            value.variantID == base && value.sourceProvider == .tcgDex && value.language == language ? value : nil
        }
        func distinct(_ map: [String: Int]?) -> Int? {
            guard let map, let value = map[reference.variantID], value > 0,
                  map.values.filter({ $0 == value }).count == 1 else { return nil }
            return value
        }
        let cachedEvidence = CardTraderMappingEvidence(
            variantID: reference.variantID, language: language,
            blueprintID: distinct(verified?.cardTraderBlueprintIDsByPrinting),
            cardmarketID: distinct(verified?.cardmarketProductIDsByPrinting)
        )
        // A provider-supplied exact CT ID already in the current pricing record
        // needs no extra network request; user-confirmed CT mappings win above us.
        if cachedEvidence.blueprintID != nil { return cachedEvidence }
        let canonical: CardLanguage = language == .japanese ? .japanese : .english
        do {
            let key = detailKey(remoteID, canonical: canonical)
            let detail: TCGDexCardDetailDTO
            if let found = recentDetails[key], Date().timeIntervalSince(found.loadedAt) < Self.detailTTL {
                detail = found.detail
            } else {
                detail = try await fetchDetail(cardID: remoteID, canonical: canonical)
            }
            try Task.checkCancellation()
            // Do not mix stale cached IDs into contradictory/newer metadata.
            return TCGDexMapper.cardTraderEvidence(detail, reference: reference)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            try Task.checkCancellation()
            // A transient metadata failure does not invalidate already stored
            // exact per-printing IDs. No aggregate or sibling prices are used.
            return cachedEvidence.cardmarketID == nil ? nil : cachedEvidence
        }
    }

    private func detailKey(_ cardID: String, canonical: CardLanguage) -> String {
        "\(canonical.identifier)|\(cardID)"
    }

    private func fetchDetail(cardID: String, canonical: CardLanguage) async throws -> TCGDexCardDetailDTO {
        guard let url = endpoints.cardDetailURL(language: canonical, cardID: cardID) else {
            throw CardDataSourceError.unsupportedLanguage(canonical)
        }
        let data = try await httpClient.data(from: url)
        try Task.checkCancellation()
        let detail = try JSONDecoder().decode(TCGDexCardDetailDTO.self, from: data)
        let key = detailKey(cardID, canonical: canonical)
        if detail.id == cardID {
            if recentDetails[key] == nil, recentDetails.count >= Self.recentDetailLimit,
               let oldest = recentDetails.min(by: { $0.value.loadedAt < $1.value.loadedAt })?.key {
                recentDetails.removeValue(forKey: oldest)
            }
            recentDetails[key] = (detail, Date())
        }
        return detail
    }
}
