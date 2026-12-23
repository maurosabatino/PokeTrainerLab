import Foundation
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLab

/// In-memory fake for the Keychain boundary: same protocol, no Security
/// framework, so settings behavior is testable without a device keychain.
private final class FakeAPIKeyStore: APIKeyStoring, @unchecked Sendable {
    private(set) var stored: [AICoachingProviderKind: String] = [:]

    func loadAPIKey(for kind: AICoachingProviderKind) throws -> String? {
        stored[kind]
    }

    func saveAPIKey(_ apiKey: String, for kind: AICoachingProviderKind) throws {
        stored[kind] = apiKey
    }

    func removeAPIKey(for kind: AICoachingProviderKind) throws {
        stored[kind] = nil
    }
}

private final class FakePreferencesRepository:
    AICoachingPreferencesRepository, @unchecked Sendable {
    private(set) var saved: AICoachingPreferences?

    func load() -> AICoachingPreferences { saved ?? .disabled }
    func save(_ preferences: AICoachingPreferences) { saved = preferences }
}

private struct FakeProvider: AICoachingProvider {
    let kind: AICoachingProviderKind = .gemini
    var validationError: AICoachingError?

    func generate(
        _ request: AICoachingRequest, apiKey: String
    ) async throws -> AICoachingResponse {
        AICoachingResponse(text: "ok", modelID: request.modelID)
    }

    func validateConnection(modelID: String, apiKey: String) async throws {
        if let validationError { throw validationError }
    }
}

@MainActor
@Suite(.serialized)
final class AICoachingSettingsTests {
    @Test
    func testOptInDefaultsOffAndKeyLivesOnlyInKeyStore() {
        let preferences = FakePreferencesRepository()
        let keyStore = FakeAPIKeyStore()
        let viewModel = AICoachingSettingsViewModel(
            preferencesRepository: preferences, keyStore: keyStore,
            provider: FakeProvider()
        )
        #expect(!(viewModel.isEnabled))
        #expect(!(viewModel.hasStoredKey))

        viewModel.setEnabled(true)
        viewModel.keyInput = "  pasted-key  "
        viewModel.saveKey()

        #expect(viewModel.hasStoredKey)
        #expect((viewModel.keyInput) == "")
        // Preferences (UserDefaults) must never contain the key.
        #expect((preferences.saved?.isEnabled) == true)
        let encoded = try? JSONEncoder().encode(preferences.saved)
        #expect(!(String(decoding: encoded ?? Data(), as: UTF8.self).contains("pasted-key")))

        viewModel.removeKey()
        #expect(!(viewModel.hasStoredKey))
        #expect(keyStore.stored.isEmpty)
    }

    @Test
    func testModelFallsBackToFreeTierDefaultWhenCleared() {
        let preferences = FakePreferencesRepository()
        let viewModel = AICoachingSettingsViewModel(
            preferencesRepository: preferences, keyStore: FakeAPIKeyStore(),
            provider: FakeProvider()
        )
        viewModel.modelInput = "  "
        viewModel.saveModel()
        #expect((viewModel.preferences.modelID) == "gemini-3.5-flash-lite")

        viewModel.modelInput = "gemini-3.6-flash"
        viewModel.saveModel()
        #expect((preferences.saved?.modelID) == "gemini-3.6-flash")
    }

    @Test
    func testConnectionTestSurfacesQuotaHonestly() async {
        let keyStore = FakeAPIKeyStore()
        try? keyStore.saveAPIKey("k", for: .gemini)
        let viewModel = AICoachingSettingsViewModel(
            preferencesRepository: FakePreferencesRepository(),
            keyStore: keyStore,
            provider: FakeProvider(
                validationError: .quotaExceeded(retryAfterSeconds: 60)
            )
        )
        viewModel.refresh()
        await viewModel.testConnection()
        #expect((viewModel.errorMessage) != nil)
        #expect(viewModel.errorMessage?.contains("60") ?? false)
        #expect((viewModel.statusMessage) == nil)
    }

    @Test
    func testSecretInputClearsOnToggleOffAndDisappearAndIsCapped() {
        let viewModel = AICoachingSettingsViewModel(
            preferencesRepository: FakePreferencesRepository(),
            keyStore: FakeAPIKeyStore(),
            provider: FakeProvider()
        )
        viewModel.setEnabled(true)
        viewModel.keyInput = "pasted-but-unsaved"
        viewModel.setEnabled(false)
        #expect((viewModel.keyInput) == "")

        viewModel.setEnabled(true)
        viewModel.keyInput = "pasted-again"
        viewModel.clearSecretInput()
        #expect((viewModel.keyInput) == "")

        viewModel.keyInput = String(
            repeating: "k", count: AICoachingSettingsViewModel.maximumKeyInputLength + 100
        )
        #expect((viewModel.keyInput.count) == (AICoachingSettingsViewModel.maximumKeyInputLength))
    }
}
