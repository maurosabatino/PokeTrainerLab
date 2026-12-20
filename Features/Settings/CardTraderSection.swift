import Observation
import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// Settings state for CardTrader BYOK. The pasted JWT exists in memory
/// only until it is verified against `GET /info` and saved to the
/// Keychain (then the field is cleared) or the section disappears. A
/// token CardTrader rejects is never saved. It is never shown back,
/// logged, or copied to preferences/backup/sync.
@Observable
@MainActor
final class CardTraderSettingsViewModel {
    private(set) var preferences: CardTraderPreferences
    private(set) var hasStoredToken = false
    private(set) var isValidating = false
    private(set) var statusMessage: String?
    private(set) var errorMessage: String?
    /// Pasted-token ceiling: CardTrader JWTs are a few hundred
    /// characters; the cap only stops an accidental/hostile
    /// mega-paste from sitting in memory (and being sent whole).
    static let maximumTokenInputLength = 4_096

    var tokenInput = "" {
        didSet {
            if tokenInput.count > Self.maximumTokenInputLength {
                tokenInput = String(tokenInput.prefix(Self.maximumTokenInputLength))
            }
        }
    }

    private let workspace: CardTraderWorkspace

    init(workspace: CardTraderWorkspace) {
        self.workspace = workspace
        preferences = workspace.preferencesRepository.load()
    }

    var isEnabled: Bool { preferences.isEnabled }
    var canSaveToken: Bool {
        !isValidating
            && !tokenInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    var canValidateStored: Bool { hasStoredToken && !isValidating }

    func refresh() {
        preferences = workspace.preferencesRepository.load()
        do {
            hasStoredToken = try workspace.tokenStore.loadToken() != nil
        } catch {
            workspace.logger.error("CardTraderSettingsViewModel keychain read failed")
            hasStoredToken = false
            errorMessage = L10n.CardTrader.errorKeychain
        }
    }

    func setEnabled(_ enabled: Bool) {
        preferences.isEnabled = enabled
        workspace.preferencesRepository.save(preferences)
        statusMessage = nil
        errorMessage = nil
        // Turning the feature off hides the field; a pasted-but-unsaved
        // token must not linger in memory behind the toggle.
        if !enabled { clearSecretInput() }
    }

    /// Drops the pasted-but-unsaved token (toggle off, section
    /// disappearing). The stored Keychain token is unaffected.
    func clearSecretInput() {
        tokenInput = ""
    }

    func setLanguageCode(_ code: String) {
        preferences.languageCode = code
        workspace.preferencesRepository.save(preferences)
    }

    func setCondition(_ condition: CardTraderConditionPreference) {
        preferences.condition = condition
        workspace.preferencesRepository.save(preferences)
    }

    /// Verifies the pasted token with `GET /info` first; only a token
    /// CardTrader accepts reaches the Keychain.
    func saveToken() async {
        let pasted = tokenInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !pasted.isEmpty else { return }
        isValidating = true
        statusMessage = nil
        errorMessage = nil
        defer { isValidating = false }
        do {
            let info = try await workspace.provider.validateToken(pasted)
            try workspace.tokenStore.saveToken(pasted)
            tokenInput = ""
            hasStoredToken = true
            statusMessage = info.username.map {
                L10n.CardTrader.statusConnectedAs($0)
            } ?? L10n.CardTrader.tokenSaved
        } catch let error as CardTraderError {
            errorMessage = L10n.CardTrader.errorText(error)
        } catch {
            workspace.logger.error("CardTraderSettingsViewModel save failed")
            errorMessage = L10n.CardTrader.errorKeychain
        }
    }

    func validateStoredToken() async {
        isValidating = true
        statusMessage = nil
        errorMessage = nil
        defer { isValidating = false }
        do {
            guard let token = try workspace.tokenStore.loadToken() else {
                throw CardTraderError.notConfigured
            }
            let info = try await workspace.provider.validateToken(token)
            statusMessage = info.username.map {
                L10n.CardTrader.statusConnectedAs($0)
            } ?? L10n.CardTrader.statusReady
        } catch let error as CardTraderError {
            errorMessage = L10n.CardTrader.errorText(error)
        } catch {
            workspace.logger.error("CardTraderSettingsViewModel validate failed")
            errorMessage = L10n.CardTrader.errorKeychain
        }
    }

    /// Removes the token and everything derived from using it:
    /// confirmed mappings and the cached quotes.
    func removeToken() {
        do {
            try workspace.tokenStore.removeToken()
            workspace.mappingStore.removeAllMappings()
            workspace.quoteCache.removeAllQuotes()
            tokenInput = ""
            hasStoredToken = false
            statusMessage = L10n.CardTrader.tokenRemoved
            errorMessage = nil
        } catch {
            workspace.logger.error("CardTraderSettingsViewModel remove failed")
            errorMessage = L10n.CardTrader.errorKeychain
        }
    }
}

struct CardTraderSection: View {
    @Environment(\.appTheme) private var appTheme
    @State private var viewModel: CardTraderSettingsViewModel
    @State private var showRemoveConfirmation = false

    init(workspace: CardTraderWorkspace) {
        _viewModel = State(
            initialValue: CardTraderSettingsViewModel(workspace: workspace)
        )
    }

    var body: some View {
        Section {
            Toggle(
                L10n.CardTrader.toggle,
                isOn: Binding(
                    get: { viewModel.isEnabled },
                    set: { viewModel.setEnabled($0) }
                )
            )
            .accessibilityIdentifier("settings.cardTrader.toggle")

            statusRow

            if viewModel.isEnabled {
                preferenceRows
                tokenRows
            }

            Text(L10n.CardTrader.privacyNote)
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
        } header: {
            Text(L10n.CardTrader.sectionTitle)
        } footer: {
            Text(L10n.CardTrader.footer)
        }
        .task { viewModel.refresh() }
        .onDisappear { viewModel.clearSecretInput() }
        .confirmationDialog(
            L10n.CardTrader.removeConfirmTitle,
            isPresented: $showRemoveConfirmation,
            titleVisibility: .visible
        ) {
            Button(L10n.CardTrader.removeToken, role: .destructive) {
                viewModel.removeToken()
            }
        } message: {
            Text(L10n.CardTrader.removeConfirmMessage)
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
        if !viewModel.isEnabled { return L10n.CardTrader.statusOff }
        return viewModel.hasStoredToken
            ? L10n.CardTrader.statusReady
            : L10n.CardTrader.statusNoToken
    }

    @ViewBuilder
    private var preferenceRows: some View {
        Picker(
            L10n.CardTrader.languageLabel,
            selection: Binding(
                get: { viewModel.preferences.languageCode },
                set: { viewModel.setLanguageCode($0) }
            )
        ) {
            ForEach(CardTraderPreferences.supportedLanguageCodes, id: \.self) { code in
                Text(verbatim: code.uppercased()).tag(code)
            }
        }
        .accessibilityIdentifier("settings.cardTrader.language")

        Picker(
            L10n.CardTrader.conditionLabel,
            selection: Binding(
                get: { viewModel.preferences.condition },
                set: { viewModel.setCondition($0) }
            )
        ) {
            ForEach(CardTraderConditionPreference.allCases, id: \.self) { condition in
                Text(L10n.CardTrader.conditionLabel(condition)).tag(condition)
            }
        }
        .accessibilityIdentifier("settings.cardTrader.condition")
    }

    @ViewBuilder
    private var tokenRows: some View {
        SecureField(
            L10n.CardTrader.tokenPlaceholder,
            text: $viewModel.tokenInput
        )
        .textContentType(.password)
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .accessibilityIdentifier("settings.cardTrader.token")
        .accessibilityLabel(L10n.CardTrader.tokenLabel)

        Button {
            Task { await viewModel.saveToken() }
        } label: {
            if viewModel.isValidating {
                HStack(spacing: PTLSpacing.xs) {
                    ProgressView()
                    Text(L10n.CardTrader.validating)
                }
            } else {
                Text(L10n.CardTrader.saveValidate)
            }
        }
        .disabled(!viewModel.canSaveToken)

        Text(L10n.CardTrader.getTokenInstructions)
            .font(.caption)
            .foregroundStyle(appTheme.palette.textSecondary)

        if viewModel.hasStoredToken {
            Button(L10n.CardTrader.validateSaved) {
                Task { await viewModel.validateStoredToken() }
            }
            .disabled(!viewModel.canValidateStored)

            Button(L10n.CardTrader.removeToken, role: .destructive) {
                showRemoveConfirmation = true
            }
        }
    }
}
