import PokeTrainerLabDomain
import SwiftUI
import UniformTypeIdentifiers
import PokeTrainerLabDesignSystem

struct DeckImportView: View {
    @Environment(\.appTheme) private var appTheme
    @State private var viewModel: DeckImportViewModel
    @State private var isShareImportPresented = false
    @State private var isPhotoImportPresented = false
    @State private var isFileImportPresented = false
    @Environment(\.dismiss) private var dismiss

    private let previewsTournamentDeck: Bool
    let onDeckImported: (Deck) -> Void

    init(
        cardRepository: CardRepository,
        deckRepository: DeckRepository,
        userProfileRepository: any UserProfileRepository,
        decklistURLFetcher: (any DecklistURLFetcher)? = nil,
        logger: AppLogger? = nil,
        tournamentDecklist: [DeckImportLine] = [],
        initialDeckName: String = "",
        onDeckImported: @escaping (Deck) -> Void
    ) {
        _viewModel = State(
            initialValue: DeckImportViewModel(
                cardRepository: cardRepository,
                deckRepository: deckRepository,
                userProfileRepository: userProfileRepository,
                decklistURLFetcher: decklistURLFetcher,
                logger: logger,
                tournamentDecklist: tournamentDecklist,
                initialDeckName: initialDeckName
            )
        )
        self.previewsTournamentDeck = !tournamentDecklist.isEmpty
        self.onDeckImported = onDeckImported
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(L10n.Decks.Import.nameSection) {
                    TextField(L10n.Decks.Import.namePlaceholder, text: Bindable(viewModel).deckName)
                        .accessibilityIdentifier("decks.import.name")
                }

                if previewsTournamentDeck, case let .resolved(deck, _, _, _) = viewModel.state {
                    summarySection(deck: deck)
                }

                if !previewsTournamentDeck { urlSection }
                if !previewsTournamentDeck { alternativeImportSection }

                textSection

                if case let .resolved(deck, resolvedLines, issues, diagnostics) = viewModel.state {
                    if !previewsTournamentDeck { summarySection(deck: deck) }
                    resolvedSection(
                        deck: deck, resolvedLines: resolvedLines,
                        issues: issues, diagnostics: diagnostics
                    )
                }

                if let error = viewModel.saveError {
                    Text(error).foregroundStyle(appTheme.palette.warning)
                }

                if case let .error(message) = viewModel.state {
                    Section {
                        Text(message)
                            .foregroundStyle(appTheme.palette.danger)
                            .font(.footnote)
                    }
                }
            }
            .disabled(viewModel.isSaving)
            .navigationTitle(L10n.Decks.Import.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Common.cancel) { dismiss() }
                }

                ToolbarItem(placement: .confirmationAction) {
                    importButton
                }
            }
        }
        .sheet(isPresented: $isShareImportPresented) {
            DeckShareImportView { payload in viewModel.applySharedPayload(payload) }
        }
        .sheet(isPresented: $isPhotoImportPresented) {
            DeckPhotoImportView { text in viewModel.applyPhotoText(text) }
        }
        .fileImporter(
            isPresented: $isFileImportPresented,
            allowedContentTypes: [.text, .commaSeparatedText, .json],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case let .success(urls):
                if let url = urls.first { viewModel.importFile(from: url) }
            case let .failure(error):
                viewModel.fileSelectionFailed(error)
            }
        }
        .task {
            if previewsTournamentDeck, case .idle = viewModel.state { await viewModel.importDeck() }
        }
        .interactiveDismissDisabled(viewModel.isSaving)
    }

    private var alternativeImportSection: some View {
        Section {
            Button {
                isShareImportPresented = true
            } label: {
                Label(L10n.DeckShare.importTitle, systemImage: "qrcode.viewfinder")
            }
            Button {
                isPhotoImportPresented = true
            } label: {
                Label(L10n.DeckPhotoImport.title, systemImage: "text.viewfinder")
            }
            Button {
                isFileImportPresented = true
            } label: {
                Label(L10n.Decks.Import.fileButton, systemImage: "doc.badge.plus")
            }
            if let fileError = viewModel.fileError {
                Label(fileError, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(appTheme.palette.warning)
            }
        } footer: {
            Text(L10n.Decks.Import.fileFooter)
        }
    }

    private var urlSection: some View {
        Section {
            HStack(spacing: PTLSpacing.sm) {
                TextField(L10n.Decks.Import.urlPlaceholder, text: Bindable(viewModel).urlText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                if viewModel.isFetchingURL {
                    ProgressView()
                } else {
                    Button(L10n.Decks.Import.urlFetch) {
                        Task { [weak viewModel = viewModel] in await viewModel?.fetchDecklistFromURL() }
                    }
                    .disabled(!viewModel.canFetchURL)
                }
            }
            if let urlError = viewModel.urlError {
                Label(urlError, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(appTheme.palette.warning)
            }
        } header: {
            Text(L10n.Decks.Import.urlSectionTitle)
        } footer: {
            Text(L10n.Decks.Import.urlFooter)
        }
    }

    private var textSection: some View {
        Section {
            TextEditor(text: Bindable(viewModel).importText)
                .accessibilityIdentifier("decks.import.text")
                .font(.system(.footnote, design: .monospaced))
                .frame(minHeight: 160)
        } header: {
            Text(L10n.Decks.Import.listSectionTitle)
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.Decks.Import.supportedFormatsTitle)
                    .font(.caption.weight(.semibold))
                Text(L10n.Decks.Import.formatPtcgl)
                Text(L10n.Decks.Import.formatItalian)
                Text(L10n.Decks.Import.formatFile)

                pasteButton
                    .padding(.top, 4)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private var pasteButton: some View {
        PasteButton(payloadType: String.self) { strings in
            if let text = strings.first {
                viewModel.pasteFromClipboard(text: text)
            }
        }
        .labelStyle(.titleAndIcon)
        .buttonBorderShape(.capsule)
        .tint(appTheme.palette.accent)
    }

    @ViewBuilder
    private var importButton: some View {
        if case .loading = viewModel.state {
            ProgressView()
        } else if case .resolved = viewModel.state {
            Button(L10n.Decks.Import.save) {
                Task { [weak viewModel = viewModel] in
                    guard let viewModel else { return }
                    if let deck = await viewModel.saveDeck() {
                        onDeckImported(deck)
                        dismiss()
                    }
                }
            }
            .disabled(viewModel.isSaving)
            .accessibilityIdentifier("tournament.saveDeck")
        } else {
            Button(L10n.Decks.importAction) {
                Task { [weak viewModel = viewModel] in await viewModel?.importDeck() }
            }
            .disabled(!viewModel.canImport)
            .accessibilityIdentifier("decks.import.resolve")
        }
    }

    @ViewBuilder
    private func resolvedSection(
        deck: Deck,
        resolvedLines: [DeckResolvedImportLine],
        issues: [DeckImportResolutionIssue],
        diagnostics: DeckImportViewModel.ImportDiagnostics
    ) -> some View {
        cardsBySection(resolvedLines: resolvedLines, unresolvedLines: deck.unresolvedImportLines)
        diagnosticsSections(diagnostics)

        if !issues.isEmpty {
            Section(L10n.Decks.Import.warnings(issues.count)) {
                ForEach(issues, id: \.self) { issue in
                    nameMismatchRow(issue)
                }
            }
        }
    }

    private func summarySection(deck: Deck) -> some View {
        Section(L10n.Decks.Import.summary) {
            LabeledContent(L10n.Decks.Import.resolvedCards) {
                Text(verbatim: "\(deck.totalCardsCount)/60")
                    .foregroundStyle(
                        deck.totalCardsCount == 60 && deck.unresolvedImportLines.isEmpty
                            ? appTheme.palette.textPrimary : appTheme.palette.warning
                    )
            }
            LabeledContent(L10n.Decks.Detail.pokemon, value: "\(deck.pokemonCount)")
            LabeledContent(L10n.Decks.Detail.trainer, value: "\(deck.trainerCount)")
            LabeledContent(L10n.Decks.Detail.energy, value: "\(deck.energyCount)")

            if !deck.unresolvedImportLines.isEmpty {
                Label(
                    L10n.Decks.Import.unresolvedCount(deck.unresolvedImportLines.count),
                    systemImage: "exclamationmark.triangle.fill"
                )
                .foregroundStyle(appTheme.palette.warning)
                .font(.footnote)
            }
        }
    }

    @ViewBuilder
    private func cardsBySection(
        resolvedLines: [DeckResolvedImportLine],
        unresolvedLines: [DeckImportLine]
    ) -> some View {
        let sections: [DeckSection] = [.pokemon, .trainer, .energy, .unknown]

        ForEach(sections, id: \.self) { section in
            // Resolved cards group by catalog type, so a card imported
            // under the wrong (or no) header previews in its real
            // section; unresolved lines keep their imported section.
            let resolved = resolvedLines.filter { resolvedSection(for: $0) == section }
            let unresolved = unresolvedLines.filter { $0.section == section }

            if !resolved.isEmpty || !unresolved.isEmpty {
                Section(section.displayName) {
                    ForEach(resolved, id: \.card.id) { line in
                        resolvedCardRow(line)
                    }

                    ForEach(unresolved, id: \.self) { line in
                        unresolvedCardRow(line)
                    }
                }
            }
        }
    }

    private func resolvedCardRow(_ resolvedLine: DeckResolvedImportLine) -> some View {
        HStack {
            Text(verbatim: "\(resolvedLine.importLine.quantity)x")
                .foregroundStyle(.secondary)
                .frame(width: 28, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(resolvedLine.card.name)
                    .font(.subheadline)
                Text(verbatim: "\(resolvedLine.card.setAbbreviation) \(resolvedLine.card.collectorNumber.full)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func unresolvedCardRow(_ line: DeckImportLine) -> some View {
        HStack {
            Text(verbatim: "\(line.quantity)x")
                .foregroundStyle(.secondary)
                .frame(width: 28, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(line.name)
                    .font(.subheadline)
                Text(L10n.Decks.Import.notFoundRow(setCode: line.setCode, collectorNumber: line.collectorNumber))
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.warning)
            }
            Spacer()
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(appTheme.palette.warning)
                .font(.caption)
        }
    }

    private func resolvedSection(for line: DeckResolvedImportLine) -> DeckSection {
        switch line.card.cardType {
        case .pokemon: .pokemon
        case .trainer: .trainer
        case .energy: .energy
        case .unknown: line.importLine.section
        }
    }

    /// Ignored lines, count warnings and unknown-section lines are
    /// always visible in the preview: nothing is lost silently.
    @ViewBuilder
    private func diagnosticsSections(
        _ diagnostics: DeckImportViewModel.ImportDiagnostics
    ) -> some View {
        if !diagnostics.warnings.isEmpty {
            Section(L10n.Decks.Import.diagnosticsTitle) {
                ForEach(Array(diagnostics.warnings.enumerated()), id: \.offset) { entry in
                    Label(warningText(entry.element), systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(appTheme.palette.warning)
                }
            }
        }
        if !diagnostics.unknownLines.isEmpty {
            Section {
                ForEach(diagnostics.unknownLines, id: \.self) { line in
                    Text(verbatim: "\(line.quantity)x \(line.name)")
                        .font(.footnote)
                }
            } header: {
                Text(L10n.Decks.Import.unknownLines(diagnostics.unknownLines.count))
            } footer: {
                Text(L10n.Decks.Import.unknownLinesFooter)
            }
        }
        if !diagnostics.ignoredLines.isEmpty {
            Section {
                ForEach(Array(diagnostics.ignoredLines.prefix(50).enumerated()), id: \.offset) { entry in
                    Text(verbatim: entry.element)
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text(L10n.Decks.Import.ignoredLines(diagnostics.ignoredLines.count))
            } footer: {
                Text(L10n.Decks.Import.ignoredLinesFooter)
            }
        }
    }

    private func warningText(_ warning: DeckImportWarning) -> String {
        switch warning {
        case let .sectionCountMismatch(section, declared, actual):
            L10n.Decks.Import.warningSectionCount(
                section: section.displayName, declared: declared, actual: actual
            )
        case let .totalCountMismatch(declared, actual):
            L10n.Decks.Import.warningTotalCount(declared: declared, actual: actual)
        case .inputTruncated:
            L10n.Decks.Import.warningTruncated
        }
    }

    @ViewBuilder
    private func nameMismatchRow(_ issue: DeckImportResolutionIssue) -> some View {
        if case let .nameMismatch(line, resolvedCardName) = issue {
            Label(
                L10n.Decks.Import.nameMismatch(imported: line.name, resolved: resolvedCardName),
                systemImage: "info.circle"
            )
            .foregroundStyle(.secondary)
            .font(.footnote)
        }
    }
}
