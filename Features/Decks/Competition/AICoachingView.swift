import Observation
import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// AI coaching for one deck (v0.6): builds the anonymized aggregate
/// payload locally, shows it verbatim, and sends it to the user's own
/// provider key only after explicit consent on that exact text.
/// Nothing is sent on appear, and the result is not persisted.
@Observable
@MainActor
final class AICoachingViewModel {
    private(set) var isConfigured = false
    private(set) var isPreparing = false
    private(set) var isSending = false
    private(set) var prompt: CoachingPrompt?
    private(set) var resultText: String?
    private(set) var errorMessage: String?
    private(set) var metaFailed = false
    var includeMeta = false

    private let format: DeckFormat
    private let matches: [MatchRecord]
    private let variants: [DeckVariant]
    private let assessments: [MatchupEntry]
    private let workspace: AICoachingWorkspace
    private let tournamentRepository: TournamentRepository?

    init(
        format: DeckFormat, matches: [MatchRecord], variants: [DeckVariant],
        assessments: [MatchupEntry], workspace: AICoachingWorkspace,
        tournamentRepository: TournamentRepository?
    ) {
        self.format = format
        self.matches = matches
        self.variants = variants
        self.assessments = assessments
        self.workspace = workspace
        self.tournamentRepository = tournamentRepository
    }

    var hasData: Bool { !matches.isEmpty }
    var canPrepare: Bool { isConfigured && hasData && !isPreparing && !isSending }
    var canSend: Bool { prompt != nil && !isSending }

    func refresh() {
        let preferences = workspace.preferencesRepository.load()
        let storedKey: String?
        do {
            storedKey = try workspace.keyStore.loadAPIKey(for: preferences.providerKind)
        } catch {
            workspace.logger.warning("AICoachingViewModel could not read the stored key")
            storedKey = nil
        }
        let hasKey = storedKey != nil
        isConfigured = preferences.isEnabled && hasKey
    }

    /// Builds the payload (optionally loading the public metagame sample
    /// first). A meta failure degrades to a payload without meta plus a
    /// visible note, never to invented meta data.
    func prepare() async {
        isPreparing = true
        errorMessage = nil
        resultText = nil
        metaFailed = false
        defer { isPreparing = false }

        var meta: MetagameSnapshot?
        if includeMeta, let tournamentRepository {
            let metagame = MetagameViewModel(
                repository: tournamentRepository, matchupRepository: nil,
                logger: workspace.logger
            )
            await metagame.load(deckID: nil, format: tournamentFormat)
            meta = metagame.snapshot
            metaFailed = meta == nil
        }

        let snapshot = BuildCoachingSnapshotUseCase().execute(CoachingSnapshotInput(
            format: format,
            matches: matches,
            variants: variants,
            matchupAssessments: assessments,
            consistency: ComputeConsistencyAnalyticsUseCase().execute(matches: matches),
            meta: meta
        ))
        let languageCode = Locale.current.language.languageCode?.identifier ?? "en"
        prompt = BuildCoachingPromptUseCase().execute(
            snapshot: snapshot, languageCode: languageCode
        )
    }

    /// Sends the previewed prompt verbatim. Re-checks opt-in and key at
    /// send time so disabling coaching or removing the key after the
    /// preview still stops the request.
    func send() async {
        guard let prompt else { return }
        let preferences = workspace.preferencesRepository.load()
        isSending = true
        errorMessage = nil
        defer { isSending = false }
        do {
            guard preferences.isEnabled,
                  let apiKey = try workspace.keyStore.loadAPIKey(
                      for: preferences.providerKind
                  )
            else {
                throw AICoachingError.notConfigured
            }
            let response = try await workspace.provider.generate(
                AICoachingRequest(
                    modelID: preferences.modelID,
                    systemPrompt: prompt.systemPrompt,
                    userPrompt: prompt.userPrompt
                ),
                apiKey: apiKey
            )
            resultText = response.text
        } catch let error as AICoachingError {
            if error != .cancelled {
                errorMessage = L10n.Settings.AICoaching.errorText(error)
            }
        } catch {
            workspace.logger.error("AICoachingViewModel send failed")
            errorMessage = L10n.Settings.AICoaching.errorKeychain
        }
    }

    private var tournamentFormat: TournamentFormat {
        switch format {
        case .standard:
            return .standard
        case .expanded:
            return .expanded
        case .unlimited:
            return .standard
        }
    }
}

struct AICoachingView: View {
    @Environment(\.appTheme) private var appTheme
    @State private var viewModel: AICoachingViewModel
    @State private var showPreview = false

    init(
        format: DeckFormat, matches: [MatchRecord], variants: [DeckVariant],
        assessments: [MatchupEntry], workspace: AICoachingWorkspace,
        tournamentRepository: TournamentRepository?
    ) {
        _viewModel = State(initialValue: AICoachingViewModel(
            format: format, matches: matches, variants: variants,
            assessments: assessments, workspace: workspace,
            tournamentRepository: tournamentRepository
        ))
    }

    var body: some View {
        List {
            Section {
                Text(L10n.Decks.Competition.Coaching.intro)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
                if !viewModel.isConfigured {
                    Label(
                        L10n.Decks.Competition.Coaching.hintDisabled,
                        systemImage: "sparkles"
                    )
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
                } else if !viewModel.hasData {
                    Text(L10n.Decks.Competition.Coaching.noData)
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
            }

            if viewModel.isConfigured && viewModel.hasData {
                Section {
                    Toggle(
                        L10n.Decks.Competition.Coaching.includeMeta,
                        isOn: $viewModel.includeMeta
                    )
                    Button {
                        Task { [weak viewModel = viewModel] in
                            await viewModel?.prepare()
                            if viewModel?.prompt != nil { showPreview = true }
                        }
                    } label: {
                        if viewModel.isPreparing {
                            HStack(spacing: PTLSpacing.xs) {
                                ProgressView()
                                Text(L10n.Decks.Competition.Coaching.preparing)
                            }
                        } else {
                            Text(L10n.Decks.Competition.Coaching.prepare)
                        }
                    }
                    .disabled(!viewModel.canPrepare)
                    .accessibilityIdentifier("coaching.prepare")
                    if viewModel.metaFailed {
                        Label(
                            L10n.Decks.Competition.Coaching.metaFailed,
                            systemImage: "exclamationmark.triangle"
                        )
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.warning)
                    }
                }
            }

            if let errorMessage = viewModel.errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.warning)
                }
            }

            if let resultText = viewModel.resultText {
                Section {
                    Text(verbatim: resultText)
                        .textSelection(.enabled)
                } header: {
                    Text(L10n.Decks.Competition.Coaching.resultTitle)
                } footer: {
                    Text(L10n.Decks.Competition.Coaching.disclaimer)
                }
            }
        }
        .navigationTitle(L10n.Decks.Competition.Coaching.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { viewModel.refresh() }
        .sheet(isPresented: $showPreview) {
            previewSheet
        }
    }

    /// The consent step: the exact payload, scrollable and selectable,
    /// with the send action naming the destination provider.
    private var previewSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: PTLSpacing.md) {
                    Text(L10n.Decks.Competition.Coaching.previewMessage)
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                    Text(verbatim: viewModel.prompt?.previewText ?? "")
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            .navigationTitle(L10n.Decks.Competition.Coaching.previewTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Decks.Competition.Coaching.cancel) {
                        showPreview = false
                    }
                    .disabled(viewModel.isSending)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { [weak viewModel = viewModel] in
                            await viewModel?.send()
                            if viewModel?.resultText != nil { showPreview = false }
                        }
                    } label: {
                        if viewModel.isSending {
                            HStack(spacing: PTLSpacing.xs) {
                                ProgressView()
                                Text(L10n.Decks.Competition.Coaching.sending)
                            }
                        } else {
                            Text(L10n.Decks.Competition.Coaching.send)
                        }
                    }
                    .disabled(!viewModel.canSend)
                    .accessibilityIdentifier("coaching.send")
                }
            }
        }
    }
}
