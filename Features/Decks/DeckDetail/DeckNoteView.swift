import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

struct DeckNoteView: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: DeckNoteViewModel
    @State private var loadAttempt = 0

    init(deckID: Deck.ID, repository: DeckNoteRepository, logger: AppLogger? = nil) {
        _viewModel = State(initialValue: DeckNoteViewModel(deckID: deckID, repository: repository, logger: logger))
    }

    var body: some View {
        @Bindable var model = viewModel

        NavigationStack {
            Form {
                if let error = model.errorMessage {
                    Section {
                        Text(error).foregroundStyle(appTheme.palette.textSecondary)
                        if !model.hasLoaded {
                            Button(L10n.Decks.Notes.retry) { loadAttempt += 1 }
                        }
                    }
                }
                if model.hasLoaded {
                    Section {
                        TextField(L10n.Decks.Notes.noteTitle, text: $model.title)
                    }
                    Section(L10n.Decks.Notes.body) {
                        TextEditor(text: $model.body)
                            .frame(minHeight: 180)
                            .accessibilityLabel(L10n.Decks.Notes.body)
                    }
                } else if model.errorMessage == nil {
                    ProgressView()
                }
            }
            .disabled(model.isSaving)
            .navigationTitle(L10n.Decks.Notes.section)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Decks.Create.cancel) { dismiss() }
                        .disabled(model.isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.Decks.Notes.save) {
                        Task {
                            if await model.save() { dismiss() }
                        }
                    }
                    .disabled(!model.hasChanges || model.isSaving)
                }
            }
        }
        .interactiveDismissDisabled(model.hasChanges || model.isSaving)
        .task(id: loadAttempt) { await model.load() }
    }
}

#Preview {
    DeckNoteView(deckID: UUID(), repository: PreviewDeckNoteRepository())
}

private actor PreviewDeckNoteRepository: DeckNoteRepository {
    private var currentNote: DeckNote?

    func note(for deckID: Deck.ID) async throws -> DeckNote? {
        currentNote
    }

    func save(_ note: DeckNote) async throws {
        currentNote = note
    }

    func delete(for deckID: Deck.ID) async throws {
        currentNote = nil
    }
}
