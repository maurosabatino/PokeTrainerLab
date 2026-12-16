import Foundation
import Observation

enum TCGDexError: LocalizedError {
    case invalidURL
    case emptyResponse

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            "URL TCGdex non valido."
        case .emptyResponse:
            "Nessuna carta trovata."
        }
    }
}

@Observable
@MainActor
final class TCGDexClient {
    private let baseURL = URL(string: "https://api.tcgdex.net/v2/it")!
    private let decoder: JSONDecoder
    @ObservationIgnored private var cachedSets: [PokemonSetBrief]?

    init() {
        decoder = JSONDecoder()
    }

    func cards(
        query: String,
        page: Int = 1,
        pageSize: Int = 100,
        localId: String = "",
        type: String = "",
        category: String = "",
        standardOnly: Bool = false
    ) async throws -> [PokemonCardSummary] {
        var components = URLComponents(url: baseURL.appending(path: "cards"), resolvingAgainstBaseURL: false)
        var items = [
            URLQueryItem(name: "pagination:page", value: String(page)),
            URLQueryItem(name: "pagination:itemsPerPage", value: String(pageSize))
        ]
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedQuery.isEmpty {
            items.append(URLQueryItem(name: "name", value: trimmedQuery))
        }
        let trimmedLocalID = localId.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedLocalID.isEmpty {
            items.append(URLQueryItem(name: "localId", value: trimmedLocalID))
        }
        if !type.isEmpty {
            items.append(URLQueryItem(name: "types", value: type))
        }
        if !category.isEmpty {
            items.append(URLQueryItem(name: "category", value: category))
        }
        if standardOnly {
            items.append(URLQueryItem(name: "legal.standard", value: "true"))
        }
        components?.queryItems = items

        guard let url = components?.url else { throw TCGDexError.invalidURL }
        let (data, _) = try await URLSession.shared.data(from: url)
        return try decoder.decode([PokemonCardSummary].self, from: data)
    }

    func sets() async throws -> [PokemonSetBrief] {
        if let cachedSets {
            return cachedSets
        }

        let url = baseURL.appending(path: "sets")
        let (data, _) = try await URLSession.shared.data(from: url)
        let sets = try decoder.decode([PokemonSetBrief].self, from: data)
        cachedSets = sets
        return sets
    }

    func setCards(id: String) async throws -> PokemonSetDetail {
        let url = baseURL.appending(path: "sets").appending(path: id)
        let (data, _) = try await URLSession.shared.data(from: url)
        return try decoder.decode(PokemonSetDetail.self, from: data)
    }

    func card(id: String) async throws -> PokemonCard {
        let url = baseURL.appending(path: "cards").appending(path: id)
        let (data, _) = try await URLSession.shared.data(from: url)
        return try decoder.decode(PokemonCard.self, from: data)
    }
}
