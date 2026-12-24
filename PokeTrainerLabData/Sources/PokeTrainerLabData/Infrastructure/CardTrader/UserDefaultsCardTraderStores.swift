import Foundation
import PokeTrainerLabDomain

/// UserDefaults-backed confirmed blueprint mappings. Mappings are
/// public catalog cross-references (no token, no prices), so plain
/// defaults are proportionate; they are never read by backup export
/// or iCloud sync.
public final class UserDefaultsCardTraderMappingStore:
    CardTraderMappingStoring, @unchecked Sendable {
    private enum Constants {
        static let key = "pokeTrainerLab.cardTrader.mappings.v1"
    }

    private let userDefaults: UserDefaults
    private let lock = NSLock()

    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
    }

    public func mapping(forVariantID variantID: String) -> CardTraderMapping? {
        loadAll()[variantID]
    }

    public func mappings(forVariantIDs variantIDs: Set<String>) -> [String: CardTraderMapping] {
        guard !variantIDs.isEmpty else { return [:] }
        return loadAll().filter { variantIDs.contains($0.key) }
    }

    public func save(_ mapping: CardTraderMapping) {
        lock.lock()
        defer { lock.unlock() }
        var all = loadAllLocked()
        all[mapping.variantID] = mapping
        persistLocked(all)
    }

    public func removeAllMappings() {
        lock.lock()
        defer { lock.unlock() }
        userDefaults.removeObject(forKey: Constants.key)
    }

    private func loadAll() -> [String: CardTraderMapping] {
        lock.lock()
        defer { lock.unlock() }
        return loadAllLocked()
    }

    private func loadAllLocked() -> [String: CardTraderMapping] {
        guard let data = userDefaults.data(forKey: Constants.key),
              let decoded = try? JSONDecoder().decode(
                  [String: CardTraderMapping].self, from: data
              )
        else { return [:] }
        return decoded
    }

    private func persistLocked(_ all: [String: CardTraderMapping]) {
        guard let data = try? JSONEncoder().encode(all) else { return }
        userDefaults.set(data, forKey: Constants.key)
    }
}

/// UserDefaults-backed quote cache, pruned on save so it cannot grow
/// without bound. Quotes are public offer data with a fetch time; the
/// client enforces the TTL, this store only persists.
public final class UserDefaultsCardTraderQuoteCache:
    CardTraderQuoteCaching, @unchecked Sendable {
    private enum Constants {
        static let key = "pokeTrainerLab.cardTrader.quoteCache.v1"
        static let maximumEntries = 200
    }

    private let userDefaults: UserDefaults
    private let lock = NSLock()

    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
    }

    public func cachedQuote(forKey key: String) -> CardTraderQuote? {
        lock.lock()
        defer { lock.unlock() }
        return loadAllLocked()[key]
    }

    public func cachedQuotes(forKeys keys: Set<String>) -> [String: CardTraderQuote] {
        guard !keys.isEmpty else { return [:] }
        lock.lock()
        defer { lock.unlock() }
        return loadAllLocked().filter { keys.contains($0.key) }
    }

    public func save(_ quote: CardTraderQuote, forKey key: String) {
        lock.lock()
        defer { lock.unlock() }
        var all = loadAllLocked()
        all[key] = quote
        if all.count > Constants.maximumEntries {
            let sorted = all.sorted { $0.value.fetchedAt < $1.value.fetchedAt }
            for (staleKey, _) in sorted.prefix(all.count - Constants.maximumEntries) {
                all.removeValue(forKey: staleKey)
            }
        }
        guard let data = try? JSONEncoder().encode(all) else { return }
        userDefaults.set(data, forKey: Constants.key)
    }

    public func removeAllQuotes() {
        lock.lock()
        defer { lock.unlock() }
        userDefaults.removeObject(forKey: Constants.key)
    }

    private func loadAllLocked() -> [String: CardTraderQuote] {
        guard let data = userDefaults.data(forKey: Constants.key),
              let decoded = try? JSONDecoder().decode(
                  [String: CardTraderQuote].self, from: data
              )
        else { return [:] }
        return decoded
    }
}
