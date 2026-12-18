import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

struct DeckImportView: View {
    @Environment(\.appTheme) private var appTheme
    @State private var viewModel: DeckImportViewModel
    @State private var isShareImportPresented = false
    @State private var isPhotoImportPresented = false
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
                }

                if previewsTournamentDeck, case let .resolved(deck, _, _) = viewModel.state {
                    summarySection(deck: deck)
                }

                if !previewsTournamentDeck { urlSection }
                if !previewsTournamentDeck { alternativeImportSection }

                textSection

                if case let .resolved(deck, resolvedLines, issues) = viewModel.state {
                    if !previewsTournamentDeck { summarySection(deck: deck) }
                    resolvedSection(deck: deck, resolvedLines: resolvedLines, issues: issues)
                }

                if let error = viewModel.saveError {
                    Text(error).foregroundStyle(PTLColors.warning)
                }

                if case let .error(message) = viewModel.state {
                    Section {
                        Text(message)
                            .foregroundStyle(PTLColors.danger)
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
                    .foregroundStyle(PTLColors.warning)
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
        .tint(PTLColors.accent(for: appTheme))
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
        }
    }

    @ViewBuilder
    private func resolvedSection(
        deck: Deck,
        resolvedLines: [DeckResolvedImportLine],
        issues: [DeckImportResolutionIssue]
    ) -> some View {
        cardsBySection(resolvedLines: resolvedLines, unresolvedLines: deck.unresolvedImportLines)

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
                            ? PTLColors.primaryText : PTLColors.warning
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
                .foregroundStyle(PTLColors.warning)
                .font(.footnote)
            }
        }
    }

    @ViewBuilder
    private func cardsBySection(
        resolvedLines: [DeckResolvedImportLine],
        unresolvedLines: [DeckImportLine]
    ) -> some View {
        let sections: [DeckSection] = [.pokemon, .trainer, .energy]

        ForEach(sections, id: \.self) { section in
            let resolved = resolvedLines.filter { $0.importLine.section == section }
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
                    .foregroundStyle(PTLColors.warning)
            }
            Spacer()
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(PTLColors.warning)
                .font(.caption)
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
