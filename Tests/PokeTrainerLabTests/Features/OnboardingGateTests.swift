import Foundation
import Testing
@testable import PokeTrainerLab

@Suite(.serialized)
final class OnboardingGateTests {
    @Test
    func testPresentsOnlyForBrandNewUser() {
        #expect(OnboardingGate.shouldPresent(.init(
            hasCompletedOnboarding: false, deckCount: 0, ownedCopiesCount: 0
        )))
        #expect(!(OnboardingGate.shouldPresent(.init(
            hasCompletedOnboarding: true, deckCount: 0, ownedCopiesCount: 0
        ))))
        #expect(!(OnboardingGate.shouldPresent(.init(
            hasCompletedOnboarding: false, deckCount: 1, ownedCopiesCount: 0
        ))))
        #expect(!(OnboardingGate.shouldPresent(.init(
            hasCompletedOnboarding: false, deckCount: 0, ownedCopiesCount: 12
        ))))
    }

    @Test
    func testCompletionStorePersists() {
        let suite = "onboarding-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = OnboardingCompletionStore(defaults: defaults)
        #expect(!(store.hasCompleted))
        store.markCompleted()
        #expect(store.hasCompleted)
    }
}
