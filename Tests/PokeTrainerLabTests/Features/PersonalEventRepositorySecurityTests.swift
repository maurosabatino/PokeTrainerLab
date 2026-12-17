import Foundation
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

final class PersonalEventRepositorySecurityTests: XCTestCase {
    func testCorruptedStoreThrowsAndIsNotOverwrittenBySave() async throws {
        let suite = "personal-events-tests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let corrupted = Data("not json".utf8)
        defaults.set(corrupted, forKey: "pokeTrainerLab.personalEvents.v1")
        let repository = UserDefaultsPersonalEventRepository(userDefaults: defaults)

        do {
            _ = try await repository.events()
            XCTFail("expected corrupted store error")
        } catch {
            XCTAssertEqual(error as? PersonalEventRepositoryError, .corruptedStore)
        }
        do {
            try await repository.save(PersonalEvent(title: "League", startsAt: Date()))
            XCTFail("expected corrupted store error")
        } catch {
            XCTAssertEqual(error as? PersonalEventRepositoryError, .corruptedStore)
        }
        // The unreadable payload is preserved for recovery, not destroyed.
        XCTAssertEqual(defaults.data(forKey: "pokeTrainerLab.personalEvents.v1"), corrupted)
    }
}
