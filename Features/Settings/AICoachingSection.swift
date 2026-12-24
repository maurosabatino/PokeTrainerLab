import Observation
import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// Settings state for AI coaching (v0.6, bring-your-own-key).
///
/// The pasted key exists in memory only until it is saved to the Keychain
/// (then the field is cleared) or the section disappears. It is never
/// shown back, logged, or copied to preferences/backup/sync.
@Observable
@MainActor
final class AICoachingSettingsViewModel {
    private(set) var preferences: AICoachingPreferences
    private(set) var hasStoredKey = false
    private(set) var isTesting = false
    private(set) var statusMessage: String?
    private(set) var errorMessage: String?
    /// Pasted-key ceiling: real Gemini keys are ~40 characters; the
    /// cap only stops an accidental/hostile mega-paste from sitting
    /// in memory (and being handed to the Keychain/provider whole).
    static let maximumKeyInputLength = 512

    var keyInput = "" {
        didSet {
            if keyInput.count > Self.maximumKeyInputLength {
                keyInput = String(keyInput.prefix(Self.maximumKeyInputLength))
            }
        }
    }
    var modelInput: String

    private let preferencesRepository: any AICoachingPreferencesRepository
    private let keyStore: any APIKeyStoring
    private let provider: any AICoachingProvider
    private let logger: AppLogger?

    init(
        preferencesRepository: any AICoachingPreferencesRepository,
        keyStore: any APIKeyStoring,
        provider: any AICoachingProvider,
        logger: AppLogger? = nil
    ) {
        self.preferencesRepository = preferencesRepository
        self.keyStore = keyStore
        self.provider = provider
        self.logger = logger
        let loaded = preferencesRepository.load()
        preferences = loaded
        modelInput = loaded.modelID
    }

    var isEnabled: Bool { preferences.isEnabled }
    var canSaveKey: Bool {
        !keyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    var canTest: Bool { hasStoredKey && !isTesting }

    func refresh() {
        preferences = preferencesRepository.load()
        modelInput = preferences.modelID
        do {
            hasStoredKey = try keyStore.loadAPIKey(for: preferences.providerKind) != nil
        } catch {
            logger?.error("AICoachingSettingsViewModel keychain read failed")
            hasStoredKey = false
            errorMessage = L10n.Settings.AICoaching.errorKeychain
        }
    }

    func setEnabled(_ enabled: Bool) {
        preferences.isEnabled = enabled
        preferencesRepository.save(preferences)
        statusMessage = nil
        errorMessage = nil
        // Turning the feature off hides the field; a pasted-but-unsaved
        // key must not linger in memory behind the toggle.
        if !enabled { clearSecretInput() }
    }

    /// Drops the pasted-but-unsaved key (toggle off, section
    /// disappearing). The stored Keychain key is unaffected.
    func clearSecretInput() {
        keyInput = ""
    }

    func saveKey() {
        do {
            try keyStore.saveAPIKey(keyInput, for: preferences.providerKind)
            keyInput = ""
            hasStoredKey = true
            statusMessage = L10n.Settings.AICoaching.keySaved
            errorMessage = nil
        } catch {
            logger?.error("AICoachingSettingsViewModel keychain save failed")
            errorMessage = L10n.Settings.AICoaching.errorKeychain
        }
    }

    func removeKey() {
        do {
            try keyStore.removeAPIKey(for: preferences.providerKind)
            keyInput = ""
            hasStoredKey = false
            statusMessage = L10n.Settings.AICoaching.keyRemoved
            errorMessage = nil
        } catch {
            logger?.error("AICoachingSettingsViewModel keychain remove failed")
            errorMessage = L10n.Settings.AICoaching.errorKeychain
        }
    }

    func saveModel() {
        let trimmed = modelInput.trimmingCharacters(in: .whitespacesAndNewlines)
        preferences.modelID = trimmed.isEmpty
            ? preferences.providerKind.defaultModelID : trimmed
        modelInput = preferences.modelID
        preferencesRepository.save(preferences)
    }

    /// Reads the model resource with the stored key: validates key and
    /// model without generating text or consuming generation quota.
    func testConnection() async {
        saveModel()
        isTesting = true
        statusMessage = nil
        errorMessage = nil
        defer { isTesting = false }
        do {
            guard let apiKey = try keyStore.loadAPIKey(for: preferences.providerKind) else {
                throw AICoachingError.notConfigured
            }
            try await provider.validateConnection(
                modelID: preferences.modelID, apiKey: apiKey
            )
            statusMessage = L10n.Settings.AICoaching.testOK
        } catch let error as AICoachingError {
            errorMessage = L10n.Settings.AICoaching.errorText(error)
        } catch {
            logger?.error("AICoachingSettingsViewModel test failed")
            errorMessage = L10n.Settings.AICoaching.errorKeychain
        }
    }
}

struct AICoachingSection: View {
    @Environment(\.appTheme) private var appTheme
    @State private var viewModel: AICoachingSettingsViewModel
    @State private var showRemoveConfirmation = false

    init(workspace: AICoachingWorkspace) {
        _viewModel = State(initialValue: AICoachingSettingsViewModel(
            preferencesRepository: workspace.preferencesRepository,
            keyStore: workspace.keyStore,
            provider: workspace.provider,
            logger: workspace.logger
        ))
    }

    var body: some View {
        Section {
            Toggle(
                L10n.Settings.AICoaching.toggle,
                isOn: Binding(
                    get: { viewModel.isEnabled },
                    set: { viewModel.setEnabled($0) }
                )
            )
            .accessibilityIdentifier("settings.aiCoaching.toggle")

            statusRow

            if viewModel.isEnabled {
                keyRows
                modelRows
                testRow
            }

            Text(L10n.Settings.AICoaching.privacyNote)
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
        } header: {
            Text(L10n.Settings.AICoaching.sectionTitle)
        } footer: {
            Text(L10n.Settings.AICoaching.footer)
        }
        .task { viewModel.refresh() }
        .onDisappear { viewModel.clearSecretInput() }
        .confirmationDialog(
            L10n.Settings.AICoaching.removeConfirmTitle,
            isPresented: $showRemoveConfirmation,
            titleVisibility: .visible
        ) {
            Button(L10n.Settings.AICoaching.removeKey, role: .destructive) {
                viewModel.removeKey()
            }
        } message: {
            Text(L10n.Settings.AICoaching.removeConfirmMessage)
        }
    }

    @ViewBuilder
    private var statusRow: some View {
        if let errorMessage = viewModel.errorMessage {
            Label(errorMessage, systemImage: "exclamationmark.triangle")
                .font(.caption)
                .foregroundStyle(appTheme.palette.warning)
        } else if let statusMessage = viewModel.statusMessage {
            Label(statusMessage, systemImage: "checkmark.circle")
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
        } else {
            Text(statusText)
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
        }
    }

    private var statusText: String {
        if !viewModel.isEnabled { return L10n.Settings.AICoaching.statusOff }
        return viewModel.hasStoredKey
            ? L10n.Settings.AICoaching.statusReady
            : L10n.Settings.AICoaching.statusNoKey
    }

    @ViewBuilder
    private var keyRows: some View {
        SecureField(
            L10n.Settings.AICoaching.keyPlaceholder,
            text: $viewModel.keyInput
        )
        .textContentType(.password)
        .autocorrectionDisabled()
        .accessibilityIdentifier("settings.aiCoaching.key")
        .accessibilityLabel(L10n.Settings.AICoaching.keyLabel)

        Button(L10n.Settings.AICoaching.saveKey) {
            viewModel.saveKey()
        }
        .disabled(!viewModel.canSaveKey)

        Text(L10n.Settings.AICoaching.getKeyInstructions)
            .font(.caption)
            .foregroundStyle(appTheme.palette.textSecondary)

        if let url = URL(string: "https://aistudio.google.com/apikey") {
            Link(L10n.Settings.AICoaching.getKeyLink, destination: url)
        }

        if viewModel.hasStoredKey {
            Button(L10n.Settings.AICoaching.removeKey, role: .destructive) {
                showRemoveConfirmation = true
            }
        }
    }

    @ViewBuilder
    private var modelRows: some View {
        LabeledContent(L10n.Settings.AICoaching.modelLabel) {
            TextField(
                viewModel.preferences.providerKind.defaultModelID,
                text: $viewModel.modelInput
            )
            .multilineTextAlignment(.trailing)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .onSubmit { viewModel.saveModel() }
            .accessibilityIdentifier("settings.aiCoaching.model")
        }
        Text(L10n.Settings.AICoaching.modelHint)
            .font(.caption)
            .foregroundStyle(appTheme.palette.textSecondary)
    }

    @ViewBuilder
    private var testRow: some View {
        Button {
            Task { [weak viewModel = viewModel] in
                await viewModel?.testConnection()
            }
        } label: {
            if viewModel.isTesting {
                HStack(spacing: PTLSpacing.xs) {
                    ProgressView()
                    Text(L10n.Settings.AICoaching.testing)
                }
            } else {
                Text(L10n.Settings.AICoaching.testButton)
            }
        }
        .disabled(!viewModel.canTest)
    }
}
