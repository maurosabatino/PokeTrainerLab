import Foundation
import PokeTrainerLabDomain

/// Public Limitless Play API for completed Pokémon TCG tournaments
/// (Standard, Expanded and Gym Leader Challenge).
public actor LimitlessTournamentRepository: TournamentRepository {
    private struct Cached<Value> {
        let value: Value
        let expires: Date
    }

    private let session: URLSession
    private let endpoint: URL?
    private let pageSize = 50
    private struct PageKey: Hashable {
        let format: TournamentFormat
        let page: Int
    }

    private var pages: [PageKey: Cached<TournamentPage>] = [:]
    private var results: [Tournament.ID: Cached<[TournamentStanding]>] = [:]
    private var retryAfter: Date?

    public init(session: URLSession = .shared, endpoint: URL? = URL(string: "https://play.limitlesstcg.com/api")) {
        self.session = session
        self.endpoint = endpoint
    }

    public func tournaments(format: TournamentFormat, page: Int) async throws -> TournamentPage {
        let key = PageKey(format: format, page: page)
        if let cached = pages[key], cached.expires > Date() { return cached.value }
        let items = [
            URLQueryItem(name: "game", value: "PTCG"), URLQueryItem(name: "format", value: format.apiID),
            URLQueryItem(name: "limit", value: String(pageSize)), URLQueryItem(name: "page", value: String(page))
        ]
        let rows: [LimitlessEventDTO] = try await request("tournaments", query: items)
        let result = TournamentPage(
            events: rows.filter { $0.game == "PTCG" && $0.format == format.apiID }.compactMap(\.event),
            hasMore: rows.count >= pageSize
        )
        pages = pages.filter { $0.value.expires > Date() }
        pages[key] = Cached(value: result, expires: Date().addingTimeInterval(300))
        return result
    }

    public func standings(tournamentID: Tournament.ID) async throws -> [TournamentStanding] {
        let isHexID = tournamentID.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
        guard tournamentID.count == 24, isHexID else { throw APIError.invalidTournament }
        if let cached = results[tournamentID], cached.expires > Date() { return cached.value }
        let rows: [LimitlessStandingDTO] = try await request("tournaments/\(tournamentID)/standings")
        let sorted = rows.map(\.standing).sorted {
            ($0.placing ?? Int.max, $0.id) < ($1.placing ?? Int.max, $1.id)
        }
        var seen = Set<String>()
        let unique = sorted.filter { seen.insert($0.id).inserted }
        results = results.filter { $0.value.expires > Date() }
        let lifetime: TimeInterval = unique.contains { $0.placing != nil } ? 1_800 : 300
        results[tournamentID] = Cached(value: unique, expires: Date().addingTimeInterval(lifetime))
        return unique
    }

    private func request<Value: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> Value {
        if let retryAfter, retryAfter > Date() { throw APIError.rateLimited }
        guard let endpoint else { throw APIError.invalidResponse }
        let url = endpoint.appendingPathComponent(path).appending(queryItems: query)
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        if http.statusCode == 429 {
            let wait = http.value(forHTTPHeaderField: "Retry-After").flatMap(TimeInterval.init) ?? 300
            retryAfter = Date().addingTimeInterval(max(1, wait))
            throw APIError.rateLimited
        }
        guard (200..<300).contains(http.statusCode) else { throw APIError.http(http.statusCode) }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let value = try decoder.singleValueContainer().decode(String.self)
            if let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(value) { return date }
            return try Date.ISO8601FormatStyle().parse(value)
        }
        return try decoder.decode(Value.self, from: data)
    }

    public enum APIError: Error {
        case invalidTournament
        case invalidResponse
        case rateLimited
        case http(Int)
    }
}
