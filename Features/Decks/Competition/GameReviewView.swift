import Foundation
import Observation
import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// AI game review for one recorded match (v1.2), on the existing Gemini
/// BYOK workspace: the minimized payload (player names replaced, no
/// deck/event/date/notes) is previewed verbatim and sent only after
/// explicit consent for that single request. The answer is shown split
/// into log facts vs model inferences and saved only on explicit opt-in.
@Observable
@MainActor
final class GameReviewViewModel {
    private(set) var isConfigured = false
    private(set) var isSending = false
    private(set) var prompt: CoachingPrompt?
    private(set) var resultText: String?
    private(set) var savedReview: SavedGameReview?
    private(set) var errorMessage: String?

    private let match: MatchRecord
    private let workspace: AICoachingWorkspace?
    private let reviewRepository: any GameReviewRepository
    private let logger: AppLogger?
    private var lastModelID: String?

    init(
        match: MatchRecord, workspace: AICoachingWorkspace?,
        reviewRepository: any GameReviewRepository, logger: AppLogger?
    ) {
        self.match = match
        self.workspace = workspace
        self.reviewRepository = reviewRepository
        self.logger = logger
    }

    var canSend: Bool { prompt != nil && !isSending }
    var displayedText: String? { resultText ?? savedReview?.text }
    var isShowingSaved: Bool { resultText == nil && savedReview != nil }

    func refresh() async {
        if let workspace {
            let preferences = workspace.preferencesRepository.load()
            let storedKey = try? workspace.keyStore.loadAPIKey(
                for: preferences.providerKind
            )
            let hasKey = (storedKey ?? nil) != nil
            isConfigured = preferences.isEnabled && hasKey
        } else {
            isConfigured = false
        }
        do {
            savedReview = try await reviewRepository.review(matchID: match.id)
        } catch {
            logger?.error("GameReview could not load saved review: \(error)")
        }
    }

    /// Builds the exact payload locally. An unrecognized log (player
    /// names not identifiable, so not redactable) builds nothing.
    func prepare() {
        errorMessage = nil
        resultText = nil
        let languageCode = Locale.current.language.languageCode?.identifier ?? "en"
        do {
            prompt = try BuildGameReviewPromptUseCase().execute(
                match: match, languageCode: languageCode
            )
        } catch {
            prompt = nil
            errorMessage = L10n.Decks.Competition.Testing.Review.unrecognized
        }
    }

    /// Sends the previewed payload verbatim, re-checking opt-in and key
    /// at send time like deck coaching does.
    func send() async {
        guard let prompt, let workspace else { return }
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
            lastModelID = response.modelID
        } catch let error as AICoachingError {
            if error != .cancelled {
                errorMessage = L10n.Settings.AICoaching.errorText(error)
            }
        } catch {
            logger?.error("GameReview send failed")
            errorMessage = L10n.Settings.AICoaching.errorKeychain
        }
    }

    /// Opt-in persistence of the model's answer for this match.
    func saveResult() async {
        guard let resultText else { return }
        do {
            let review = SavedGameReview(
                matchID: match.id, modelID: lastModelID ?? "", text: resultText
            )
            try await reviewRepository.save(review)
            savedReview = review
        } catch {
            logger?.error("GameReview could not save review: \(error)")
            errorMessage = L10n.Decks.Competition.writeError
        }
    }

    func deleteSaved() async {
        do {
            try await reviewRepository.deleteReview(matchID: match.id)
            savedReview = nil
        } catch {
            logger?.error("GameReview could not delete saved review: \(error)")
            errorMessage = L10n.Decks.Competition.writeError
        }
    }
}

struct GameReviewView: View {
    @Environment(\.appTheme) private var appTheme
    @State private var viewModel: GameReviewViewModel
    @State private var showPreview = false
    private let match: MatchRecord

    init(
        match: MatchRecord, workspace: AICoachingWorkspace?,
        reviewRepository: any GameReviewRepository, logger: AppLogger?
    ) {
        self.match = match
        _viewModel = State(initialValue: GameReviewViewModel(
            match: match, workspace: workspace,
            reviewRepository: reviewRepository, logger: logger
        ))
    }

    var body: some View {
        List {
            Section {
                LabeledContent(L10n.Decks.Competition.opponent) {
                    Text(verbatim: match.opponentArchetype.name)
                }
                LabeledContent(L10n.Decks.Competition.outcomeTitle) {
                    Text(L10n.Decks.Competition.outcome(match.outcome))
                }
                Text(L10n.Decks.Competition.Testing.Review.intro)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
                if !viewModel.isConfigured {
                    Label(
                        L10n.Decks.Competition.Testing.Review.hintDisabled,
                        systemImage: "sparkles"
                    )
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
                }
            }
            if viewModel.isConfigured {
                Section {
                    Button {
                        viewModel.prepare()
                        if viewModel.prompt != nil { showPreview = true }
                    } label: {
                        Label(
                            L10n.Decks.Competition.Testing.Review.prepare,
                            systemImage: "sparkles"
                        )
                    }
                    .disabled(viewModel.isSending)
                    .accessibilityIdentifier("testingLab.review.prepare")
                }
            }
            if let errorMessage = viewModel.errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.warning)
                }
            }
            if let displayedText = viewModel.displayedText {
                reviewSections(displayedText)
            }
        }
        .navigationTitle(L10n.Decks.Competition.Testing.Review.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.refresh() }
        .sheet(isPresented: $showPreview) { previewSheet }
    }

    @ViewBuilder
    private func reviewSections(_ text: String) -> some View {
        let sections = BuildGameReviewPromptUseCase.parseSections(text)
        if viewModel.isShowingSaved {
            Section {
                Label(
                    L10n.Decks.Competition.Testing.Review.saved,
                    systemImage: "bookmark"
                )
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
                Button(
                    L10n.Decks.Competition.Testing.Review.deleteSaved,
                    role: .destructive
                ) {
                    Task { await viewModel.deleteSaved() }
                }
                .accessibilityIdentifier("testingLab.review.deleteSaved")
            } header: {
                Text(L10n.Decks.Competition.Testing.Review.savedTitle)
            }
        }
        if !sections.facts.isEmpty {
            Section {
                Text(verbatim: sections.facts).textSelection(.enabled)
            } header: {
                Text(L10n.Decks.Competition.Testing.Review.facts)
            }
        }
        if !sections.inferences.isEmpty {
            Section {
                Text(verbatim: sections.inferences).textSelection(.enabled)
            } header: {
                Text(L10n.Decks.Competition.Testing.Review.inferences)
            }
        }
        if !sections.testNext.isEmpty {
            Section {
                Text(verbatim: sections.testNext).textSelection(.enabled)
            } header: {
                Text(L10n.Decks.Competition.Testing.Review.testNext)
            }
        }
        Section {
            if viewModel.resultText != nil && !viewModel.isShowingSaved {
                Button {
                    Task { await viewModel.saveResult() }
                } label: {
                    Label(
                        L10n.Decks.Competition.Testing.Review.save,
                        systemImage: "bookmark"
                    )
                }
                .accessibilityIdentifier("testingLab.review.save")
            }
        } footer: {
            Text(L10n.Decks.Competition.Testing.Review.disclaimer)
        }
    }

    /// The consent step: the exact minimized payload, scrollable and
    /// selectable, with the send action naming the destination provider.
    private var previewSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: PTLSpacing.md) {
                    Text(L10n.Decks.Competition.Testing.Review.previewMessage)
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                    Text(verbatim: viewModel.prompt?.previewText ?? "")
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            .navigationTitle(L10n.Decks.Competition.Testing.Review.previewTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Decks.Competition.Testing.cancel) {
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
                                Text(L10n.Decks.Competition.Testing.Review.sending)
                            }
                        } else {
                            Text(L10n.Decks.Competition.Testing.Review.send)
                        }
                    }
                    .disabled(!viewModel.canSend)
                    .accessibilityIdentifier("testingLab.review.send")
                }
            }
        }
    }
}
