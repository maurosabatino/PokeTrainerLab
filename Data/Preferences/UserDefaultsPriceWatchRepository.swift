import Foundation
import PokeTrainerLabDomain

/// Price watches in UserDefaults as one JSON blob (same pattern as the
/// ban list / personal events stores). Small, local-only, no account.
struct UserDefaultsPriceWatchRepository: PriceWatchRepository {
    static let defaultsKey = "prices.watchlist.v1"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func watchItems() async throws -> [PriceWatchItem] {
        guard let data = defaults.data(forKey: Self.defaultsKey) else { return [] }
        return try JSONDecoder().decode([PriceWatchItem].self, from: data)
            .sorted { $0.cardName.lowercased() < $1.cardName.lowercased() }
    }

    func save(_ item: PriceWatchItem) async throws {
        var items = try await watchItems()
        items.removeAll { $0.variantID == item.variantID }
        items.append(item)
        try store(items)
    }

    func saveAll(_ items: [PriceWatchItem]) async throws {
        var stored = try await watchItems()
        let replaced = Set(items.map(\.variantID))
        stored.removeAll { replaced.contains($0.variantID) }
        stored.append(contentsOf: items)
        try store(stored)
    }

    func deleteWatchItem(variantID: String) async throws {
        var items = try await watchItems()
        items.removeAll { $0.variantID == variantID }
        try store(items)
    }

    private func store(_ items: [PriceWatchItem]) throws {
        defaults.set(try JSONEncoder().encode(items), forKey: Self.defaultsKey)
    }
}
