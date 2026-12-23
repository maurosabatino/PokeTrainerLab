import Foundation
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLab

@Suite(.serialized)
final class PersonalEventRepositorySecurityTests {
    @Test
    func testCorruptedStoreThrowsAndIsNotOverwrittenBySave() async throws {
        let suite = "personal-events-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let corrupted = Data("not json".utf8)
        defaults.set(corrupted, forKey: "pokeTrainerLab.personalEvents.v1")
        let repository = UserDefaultsPersonalEventRepository(userDefaults: defaults)

        do {
            _ = try await repository.events()
            Issue.record(Comment(rawValue: "expected corrupted store error"))
        } catch {
            #expect((error as? PersonalEventRepositoryError) == .corruptedStore)
        }
        do {
            try await repository.save(PersonalEvent(title: "League", startsAt: Date()))
            Issue.record(Comment(rawValue: "expected corrupted store error"))
        } catch {
            #expect((error as? PersonalEventRepositoryError) == .corruptedStore)
        }
        // The unreadable payload is preserved for recovery, not destroyed.
        #expect((defaults.data(forKey: "pokeTrainerLab.personalEvents.v1")) == corrupted)
    }
}
