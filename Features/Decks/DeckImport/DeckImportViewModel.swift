import Foundation
import Observation
import PokeTrainerLabDomain
import PokeTrainerLabData

@Observable
@MainActor
final class DeckImportViewModel {
    enum State {
        case idle
        case loading
        case resolved(Deck, resolvedLines: [DeckResolvedImportLine], issues: [DeckImportResolutionIssue])
        case error(String)
    }

    var deckName: String = ""
    var importText: String = ""
    private(set) var state: State = .idle
    private(set) var isSaving = false

    private let cardRepository: CardRepository
    private let deckRepository: DeckRepository
    private let parseDeckImportUseCase: ParseDeckImportUseCase
    private let resolveDeckImportLinesUseCase: ResolveDeckImportLinesUseCase
    private let buildDeckFromResolvedImportUseCase: BuildDeckFromResolvedImportUseCase
    private let userProfileRepository: any UserProfileRepository
    private let logger: AppLogger?

    var canImport: Bool {
        !deckName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !importText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    init(
        cardRepository: CardRepository,
        deckRepository: DeckRepository,
        parseDeckImportUseCase: ParseDeckImportUseCase = ParseDeckImportUseCase(),
        resolveDeckImportLinesUseCase: ResolveDeckImportLinesUseCase = ResolveDeckImportLinesUseCase(),
        buildDeckFromResolvedImportUseCase: BuildDeckFromResolvedImportUseCase = BuildDeckFromResolvedImportUseCase(),
        userProfileRepository: any UserProfileRepository = UserDefaultsUserProfileRepository(),
        logger: AppLogger? = nil
    ) {
        self.cardRepository = cardRepository
        self.deckRepository = deckRepository
        self.parseDeckImportUseCase = parseDeckImportUseCase
        self.resolveDeckImportLinesUseCase = resolveDeckImportLinesUseCase
        self.buildDeckFromResolvedImportUseCase = buildDeckFromResolvedImportUseCase
        self.userProfileRepository = userProfileRepository
        self.logger = logger
    }

    func importDeck() async {
        let name = deckName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            return
        }

        state = .loading

        do {
            let parseResult = parseDeckImportUseCase.execute(text: importText)
            let resolution = try await resolveDeckImportLinesUseCase.execute(
                lines: parseResult.lines,
                repository: cardRepository,
                language: userProfileRepository.load().cardLanguage
            )

            let unresolvedLines = resolution.issues.compactMap { issue -> DeckImportLine? in
                switch issue {
                case let .cardNotFound(line): return line
                case let .setNotInCatalog(line): return line
                case .nameMismatch: return nil
                }
            }

            let nameMismatchIssues = resolution.issues.filter {
                if case .nameMismatch = $0 { return true }
                return false
            }

            let deck = buildDeckFromResolvedImportUseCase.execute(
                name: name,
                resolvedLines: resolution.resolvedLines,
                unresolvedLines: unresolvedLines
            )

            guard !deck.cards.isEmpty else {
                state = .error("Nessuna carta riconosciuta. Controlla il formato del testo e riprova.")
                return
            }

            state = .resolved(deck, resolvedLines: resolution.resolvedLines, issues: nameMismatchIssues)
        } catch {
            logger?.error("Failed importing deck: \(error)")
            state = .error("Errore durante la ricerca delle carte, riprova.")
        }
    }

    func pasteFromClipboard(text: String) {
        importText = text
    }

    func saveDeck() async -> Deck? {
        guard case let .resolved(deck, _, _) = state else {
            return nil
        }

        isSaving = true

        do {
            try await deckRepository.save(deck)
            isSaving = false
            return deck
        } catch {
            logger?.error("Failed saving deck: \(error)")
            isSaving = false
            return nil
        }
    }

    func reset() {
        state = .idle
        deckName = ""
        importText = ""
    }
}
