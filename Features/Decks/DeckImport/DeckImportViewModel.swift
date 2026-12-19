import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class DeckImportViewModel {
    /// Everything the parser could not silently absorb: ignored
    /// lines, count-mismatch warnings and section-unknown lines.
    /// Shown in the preview so no card is lost without a trace.
    struct ImportDiagnostics: Hashable {
        var ignoredLines: [String] = []
        var warnings: [DeckImportWarning] = []
        var unknownLines: [DeckImportLine] = []

        var isEmpty: Bool {
            ignoredLines.isEmpty && warnings.isEmpty && unknownLines.isEmpty
        }
    }

    enum State {
        case idle
        case loading
        case resolved(
            Deck,
            resolvedLines: [DeckResolvedImportLine],
            issues: [DeckImportResolutionIssue],
            diagnostics: ImportDiagnostics
        )
        case error(String)
    }

    var deckName: String = "" {
        didSet { invalidatePreview() }
    }
    var importText: String = "" {
        didSet { invalidatePreview() }
    }
    var urlText: String = ""
    private(set) var isFetchingURL = false
    private(set) var urlError: String?
    private(set) var fileError: String?
    private(set) var saveError: String?
    private(set) var state: State = .idle
    private(set) var isSaving = false

    private var previewRevision = 0
    private let tournamentDecklist: [DeckImportLine]
    private let originalImportText: String
    private let cardRepository: CardRepository
    private let deckRepository: DeckRepository
    private let parseDeckFileUseCase = ParseDeckFileUseCase()
    private let resolveDeckImportLinesUseCase: ResolveDeckImportLinesUseCase
    private let buildDeckFromResolvedImportUseCase: BuildDeckFromResolvedImportUseCase
    private let userProfileRepository: any UserProfileRepository
    private let decklistURLFetcher: (any DecklistURLFetcher)?
    private let extractDecklistTextUseCase = ExtractDecklistTextUseCase()
    private let logger: AppLogger?

    var canImport: Bool {
        !deckName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !importText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    init(
        cardRepository: CardRepository,
        deckRepository: DeckRepository,
        parseDeckImportUseCase _: ParseDeckImportUseCase = ParseDeckImportUseCase(),
        resolveDeckImportLinesUseCase: ResolveDeckImportLinesUseCase = ResolveDeckImportLinesUseCase(),
        buildDeckFromResolvedImportUseCase: BuildDeckFromResolvedImportUseCase = BuildDeckFromResolvedImportUseCase(),
        userProfileRepository: any UserProfileRepository,
        decklistURLFetcher: (any DecklistURLFetcher)? = nil,
        logger: AppLogger? = nil,
        tournamentDecklist: [DeckImportLine] = [],
        initialDeckName: String = ""
    ) {
        let text = Self.decklistText(tournamentDecklist)
        self.tournamentDecklist = tournamentDecklist
        self.originalImportText = text
        self.cardRepository = cardRepository
        self.deckRepository = deckRepository
        self.resolveDeckImportLinesUseCase = resolveDeckImportLinesUseCase
        self.buildDeckFromResolvedImportUseCase = buildDeckFromResolvedImportUseCase
        self.userProfileRepository = userProfileRepository
        self.decklistURLFetcher = decklistURLFetcher
        self.logger = logger
        self.deckName = initialDeckName
        self.importText = text
    }

    func importDeck() async {
        let name = deckName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canImport, !isSaving else {
            return
        }

        let text = importText
        let revision = previewRevision
        state = .loading

        do {
            let isOriginalTournamentList = !tournamentDecklist.isEmpty && text == originalImportText
            // One entry point for decklist text, CSV and JSON (paste
            // and file share it); a structurally invalid file is a
            // visible error, never a partial silent import.
            let parsed = isOriginalTournamentList
                ? DeckImportResult(lines: tournamentDecklist, ignoredLines: [])
                : try parseDeckFileUseCase.execute(text: text).result
            let lines = parsed.lines
            let resolution = try await resolveDeckImportLinesUseCase.execute(
                lines: lines,
                repository: cardRepository,
                language: userProfileRepository.load().cardLanguage
            )

            try Task.checkCancellation()
            guard previewRevision == revision else { return }

            let unresolvedLines = Self.unresolvedLines(from: resolution.issues)
            let nameMismatchIssues = resolution.issues.filter(\.isNameMismatch)

            let deck = buildDeckFromResolvedImportUseCase.execute(
                name: name,
                resolvedLines: resolution.resolvedLines,
                unresolvedLines: unresolvedLines
            )

            guard !deck.cards.isEmpty || !unresolvedLines.isEmpty else {
                state = .error(L10n.Decks.Import.noCardsRecognized)
                return
            }

            state = .resolved(
                deck,
                resolvedLines: resolution.resolvedLines,
                issues: nameMismatchIssues,
                diagnostics: ImportDiagnostics(
                    ignoredLines: parsed.ignoredLines,
                    warnings: parsed.warnings,
                    unknownLines: parsed.unknownLines
                )
            )
        } catch is CancellationError {
            if previewRevision == revision { state = .idle }
        } catch let error as DeckFileImportError {
            guard previewRevision == revision else { return }
            logger?.warning("Deck file import rejected: \(error)")
            state = .error(Self.fileErrorMessage(for: error))
        } catch {
            guard previewRevision == revision else { return }
            logger?.error("Failed importing deck: \(error)")
            state = .error(L10n.Decks.Import.searchError)
        }
    }

    private static func unresolvedLines(from issues: [DeckImportResolutionIssue]) -> [DeckImportLine] {
        issues.compactMap { issue -> DeckImportLine? in
            switch issue {
            case let .cardNotFound(line): return line
            case let .setNotInCatalog(line): return line
            case .nameMismatch: return nil
            }
        }
    }

    func pasteFromClipboard(text: String) {
        // A pasted JSON deck may carry its name; adopt it only when
        // the user has not typed one, never clobbering their input.
        if deckName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let suggested = try? parseDeckFileUseCase.execute(text: text).suggestedName {
            deckName = suggested
        }
        fileError = nil
        importText = text
    }

    /// Imports a `.txt` / `.csv` / `.json` deck file into the same
    /// name/text fields as a paste, so preview and resolution stay
    /// identical. Size-capped and validated before anything is shown.
    func importFile(from url: URL) {
        fileError = nil
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }
        do {
            if let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
               size > ParseDeckFileUseCase.maxFileCharacters {
                throw DeckFileImportError.tooLarge(
                    limitCharacters: ParseDeckFileUseCase.maxFileCharacters
                )
            }
            let data = try Data(contentsOf: url)
            guard data.count <= ParseDeckFileUseCase.maxFileCharacters else {
                throw DeckFileImportError.tooLarge(
                    limitCharacters: ParseDeckFileUseCase.maxFileCharacters
                )
            }
            guard let text = String(data: data, encoding: .utf8) else {
                throw DeckFileImportError.invalidDocument("encoding")
            }
            let parsed = try parseDeckFileUseCase.execute(text: text)
            deckName = parsed.suggestedName
                ?? url.deletingPathExtension().lastPathComponent
            importText = text
        } catch let error as DeckFileImportError {
            logger?.warning("Deck file import rejected: \(error)")
            fileError = Self.fileErrorMessage(for: error)
        } catch {
            logger?.error("Failed reading deck file: \(error)")
            fileError = L10n.Decks.Import.fileInvalid
        }
    }

    func fileSelectionFailed(_ error: Error) {
        logger?.warning("Deck file selection failed: \(error)")
        fileError = L10n.Decks.Import.fileInvalid
    }

    private static func fileErrorMessage(for error: DeckFileImportError) -> String {
        switch error {
        case .tooLarge:
            L10n.Decks.Import.fileTooLarge
        case let .unsupportedSchemaVersion(version):
            L10n.Decks.Import.fileUnsupportedVersion(version)
        case .empty, .invalidCSVHeader, .invalidJSON, .invalidDocument:
            L10n.Decks.Import.fileInvalid
        }
    }

    /// Shared-deck payload confirmed in the QR preview: fills the same
    /// name/text fields as a manual paste, so catalog resolution and the
    /// import confirmation stay identical for every source.
    func applySharedPayload(_ payload: DeckSharePayload) {
        deckName = payload.deckName
        importText = payload.decklistText
    }

    /// OCR lines confirmed/corrected in the photo preview.
    func applyPhotoText(_ text: String) {
        importText = text
    }

    var canFetchURL: Bool {
        decklistURLFetcher != nil && !isFetchingURL
            && !urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Fetches a decklist page and fills the same text field the manual
    /// paste uses, so preview/resolution stay identical. Every failure is
    /// reported as what it is; a page without a readable list (JavaScript
    /// rendering, RK9) says to paste the text instead.
    func fetchDecklistFromURL() async {
        guard let decklistURLFetcher, canFetchURL else { return }
        let trimmed = urlText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), url.host != nil else {
            urlError = L10n.Decks.Import.urlInvalid
            return
        }
        isFetchingURL = true
        urlError = nil
        defer { isFetchingURL = false }
        do {
            let fetched = try await decklistURLFetcher.fetchText(from: url)
            guard let extracted = extractDecklistTextUseCase.execute(fetchedText: fetched) else {
                urlError = L10n.Decks.Import.urlNoDecklist
                return
            }
            importText = extracted
        } catch let error as DecklistURLFetchError {
            logger?.warning("Decklist URL fetch failed: \(error)")
            urlError = Self.urlErrorMessage(for: error)
        } catch {
            logger?.warning("Decklist URL fetch failed: \(error)")
            urlError = L10n.Decks.Import.urlNetworkError
        }
    }

    private static func urlErrorMessage(for error: DecklistURLFetchError) -> String {
        switch error {
        case .invalidURL:
            L10n.Decks.Import.urlInvalid
        case .unsupportedScheme:
            L10n.Decks.Import.urlHTTPSOnly
        case let .httpStatus(status):
            L10n.Decks.Import.urlHTTPError(status)
        case .responseTooLarge:
            L10n.Decks.Import.urlTooLarge
        case .unsupportedContentType:
            L10n.Decks.Import.urlUnsupportedContent
        case .network:
            L10n.Decks.Import.urlNetworkError
        }
    }

    func saveDeck() async -> Deck? {
        guard !isSaving, case let .resolved(deck, _, _, _) = state else {
            return nil
        }

        isSaving = true
        saveError = nil
        defer { isSaving = false }

        do {
            try await deckRepository.save(deck)
            return deck
        } catch {
            logger?.error("Failed saving deck: \(error)")
            saveError = L10n.Decks.Builder.saveFailed
            return nil
        }
    }

    func reset() {
        deckName = ""
        importText = ""
        invalidatePreview()
    }

    private func invalidatePreview() {
        previewRevision += 1
        state = .idle
        saveError = nil
    }

    private static func decklistText(_ lines: [DeckImportLine]) -> String {
        let headers: [(DeckSection, String)] = [
            (.pokemon, "Pokémon:"), (.trainer, "Trainer:"),
            (.energy, "Energy:"), (.unknown, "Unresolved / Unknown:")
        ]
        return headers.compactMap { section, header in
            let group = lines.filter { $0.section == section }
            guard !group.isEmpty else { return nil }
            return ([header] + group.map { line in
                line.hasPrintingReference
                    ? "\(line.quantity) \(line.name) \(line.setCode) \(line.collectorNumber)"
                    : "\(line.quantity) \(line.name)"
            }).joined(separator: "\n")
        }.joined(separator: "\n\n")
    }
}
