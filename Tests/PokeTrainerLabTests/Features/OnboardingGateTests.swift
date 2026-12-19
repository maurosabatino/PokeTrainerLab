import Foundation
import XCTest
@testable import PokeTrainerLab

final class OnboardingGateTests: XCTestCase {
    func testPresentsOnlyForBrandNewUser() {
        XCTAssertTrue(OnboardingGate.shouldPresent(.init(
            hasCompletedOnboarding: false, deckCount: 0, ownedCopiesCount: 0
        )))
        XCTAssertFalse(OnboardingGate.shouldPresent(.init(
            hasCompletedOnboarding: true, deckCount: 0, ownedCopiesCount: 0
        )))
        XCTAssertFalse(OnboardingGate.shouldPresent(.init(
            hasCompletedOnboarding: false, deckCount: 1, ownedCopiesCount: 0
        )))
        XCTAssertFalse(OnboardingGate.shouldPresent(.init(
            hasCompletedOnboarding: false, deckCount: 0, ownedCopiesCount: 12
        )))
    }

    func testCompletionStorePersists() {
        let suite = "onboarding-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = OnboardingCompletionStore(defaults: defaults)
        XCTAssertFalse(store.hasCompleted)
        store.markCompleted()
        XCTAssertTrue(store.hasCompleted)
    }
}
