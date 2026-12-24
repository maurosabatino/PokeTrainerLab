import Foundation
import PokeTrainerLabDomain

/// UserDefaults-backed league-day store (v1.3): tournament sessions,
/// manual Championship Points and card loans in one small JSON
/// envelope, local to the device and fully offline. Not part of
/// backup or iCloud sync.
///
/// Retrocompatible by construction: the envelope version is recorded
/// but every collection inside `LeagueDayStore` decodes optionally, so
/// payloads written before a collection existed still load. A stored
/// value that cannot be decoded throws instead of reading as empty —
/// the next save must never silently destroy the player's day, CP
/// history or loan checklist (same rule as the personal calendar).
final class UserDefaultsLeagueDayRepository: LeagueDayRepository, @unchecked Sendable {
    private enum Constants {
        static let key = "pokeTrainerLab.leagueDay.v1"
    }

    private struct Envelope: Codable {
        var version = 1
        var store = LeagueDayStore()

        private enum CodingKeys: String, CodingKey {
            case version, store
        }

        init() {}

        init(store: LeagueDayStore) {
            self.store = store
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
            // A bare store payload (no envelope) also decodes: try the
            // nested store first, then the container itself.
            if let nested = try container.decodeIfPresent(LeagueDayStore.self, forKey: .store) {
                store = nested
            } else {
                store = try LeagueDayStore(from: decoder)
            }
        }
    }

    private let userDefaults: UserDefaults
    private let lock = NSLock()

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
    }

    func store() async throws -> LeagueDayStore {
        try load()
    }

    func saveSession(_ session: LeagueDaySession) async throws {
        try mutate { store in
            store.sessions.removeAll { $0.id == session.id }
            store.sessions.append(session)
        }
    }

    func deleteSession(id: LeagueDaySession.ID) async throws {
        try mutate { $0.sessions.removeAll { $0.id == id } }
    }

    func saveChampionshipPoints(_ entry: ChampionshipPointsEntry) async throws {
        try mutate { store in
            store.championshipPoints.removeAll { $0.id == entry.id }
            store.championshipPoints.append(entry)
        }
    }

    func deleteChampionshipPoints(id: ChampionshipPointsEntry.ID) async throws {
        try mutate { $0.championshipPoints.removeAll { $0.id == id } }
    }

    func saveLoan(_ loan: CardLoan) async throws {
        try mutate { store in
            store.loans.removeAll { $0.id == loan.id }
            store.loans.append(loan)
        }
    }

    func deleteLoan(id: CardLoan.ID) async throws {
        try mutate { $0.loans.removeAll { $0.id == id } }
    }

    // Synchronous helpers keep NSLock out of async contexts.
    private func mutate(_ change: (inout LeagueDayStore) -> Void) throws {
        lock.lock()
        defer { lock.unlock() }
        var store = try loadLocked()
        change(&store)
        try storeLocked(store)
    }

    private func load() throws -> LeagueDayStore {
        lock.lock()
        defer { lock.unlock() }
        return try loadLocked()
    }

    private func loadLocked() throws -> LeagueDayStore {
        guard let data = userDefaults.data(forKey: Constants.key) else {
            return LeagueDayStore()
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            return try decoder.decode(Envelope.self, from: data).store
        } catch {
            throw LeagueDayRepositoryError.corruptedStore
        }
    }

    private func storeLocked(_ store: LeagueDayStore) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        userDefaults.set(try encoder.encode(Envelope(store: store)), forKey: Constants.key)
    }
}

/// Stored league-day data exists but cannot be decoded. Surfaced,
/// never silently replaced with an empty store.
enum LeagueDayRepositoryError: Error, Equatable {
    case corruptedStore
}
