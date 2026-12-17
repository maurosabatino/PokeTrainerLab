import Foundation
import PokeTrainerLabDomain

/// UserDefaults-backed personal calendar: one small JSON array, local to
/// the device. A corrupted stored value throws instead of reading as an
/// empty calendar: the previous behaviour let the next save silently
/// overwrite (destroy) every stored event. Events are not part of
/// backup or iCloud sync.
final class UserDefaultsPersonalEventRepository: PersonalEventRepository, @unchecked Sendable {
    private enum Constants {
        static let key = "pokeTrainerLab.personalEvents.v1"
    }

    private let userDefaults: UserDefaults
    private let lock = NSLock()

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
    }

    func events() async throws -> [PersonalEvent] {
        try load().sorted { ($0.startsAt, $0.title) < ($1.startsAt, $1.title) }
    }

    func save(_ event: PersonalEvent) async throws {
        try performSave(event)
    }

    func delete(id: PersonalEvent.ID) async throws {
        try performDelete(id: id)
    }

    // Synchronous helpers keep NSLock out of async contexts.
    private func performSave(_ event: PersonalEvent) throws {
        lock.lock()
        defer { lock.unlock() }
        var events = try loadLocked()
        events.removeAll { $0.id == event.id }
        events.append(event)
        try storeLocked(events)
    }

    private func performDelete(id: PersonalEvent.ID) throws {
        lock.lock()
        defer { lock.unlock() }
        var events = try loadLocked()
        events.removeAll { $0.id == id }
        try storeLocked(events)
    }

    private func load() throws -> [PersonalEvent] {
        lock.lock()
        defer { lock.unlock() }
        return try loadLocked()
    }

    private func loadLocked() throws -> [PersonalEvent] {
        guard let data = userDefaults.data(forKey: Constants.key) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            return try decoder.decode([PersonalEvent].self, from: data)
        } catch {
            throw PersonalEventRepositoryError.corruptedStore
        }
    }

    private func storeLocked(_ events: [PersonalEvent]) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        userDefaults.set(try encoder.encode(events), forKey: Constants.key)
    }
}


/// Stored calendar data exists but cannot be decoded. Surfaced, never
/// silently replaced with an empty calendar.
enum PersonalEventRepositoryError: Error, Equatable {
    case corruptedStore
}
