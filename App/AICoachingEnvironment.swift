import PokeTrainerLabDomain
import SwiftUI

/// Everything AI coaching needs, injected once from the composition root:
/// preferences (opt-in/model), the Keychain key store, and the provider.
/// Constructing it touches neither the Keychain nor the network; both are
/// only used after the user opts in and confirms a payload preview.
struct AICoachingWorkspace {
    let preferencesRepository: any AICoachingPreferencesRepository
    let keyStore: any APIKeyStoring
    let provider: any AICoachingProvider
    let logger: AppLogger
}

private struct AICoachingWorkspaceKey: EnvironmentKey {
    static let defaultValue: AICoachingWorkspace? = nil
}

extension EnvironmentValues {
    var aiCoachingWorkspace: AICoachingWorkspace? {
        get { self[AICoachingWorkspaceKey.self] }
        set { self[AICoachingWorkspaceKey.self] = newValue }
    }
}
