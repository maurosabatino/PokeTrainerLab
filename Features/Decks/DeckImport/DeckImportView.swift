import SwiftUI

struct DeckImportView: View {
    @State private var viewModel: DeckImportViewModel
    @Environment(\.dismiss) private var dismiss

    let onDeckImported: (Deck) -> Void

    init(
        cardRepository: CardRepository,
        deckRepository: DeckRepository,
        userProfileRepository: any UserProfileRepository = UserDefaultsUserProfileRepository(),
        logger: AppLogger? = nil,
        onDeckImported: @escaping (Deck) -> Void
    ) {
        _viewModel = State(
            initialValue: DeckImportViewModel(
                cardRepository: cardRepository,
                deckRepository: deckRepository,
                userProfileRepository: userProfileRepository,
                logger: logger
            )
        )
        self.onDeckImported = onDeckImported
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Nome mazzo") {
                    TextField("es. Dragapult ex", text: Bindable(viewModel).deckName)
                }

                textSection

                if case let .resolved(deck, resolvedLines, issues) = viewModel.state {
                    resolvedSection(deck: deck, resolvedLines: resolvedLines, issues: issues)
                }

                if case let .error(message) = viewModel.state {
                    Section {
                        Text(message)
                            .foregroundStyle(.red)
                            .font(.footnote)
                    }
                }
            }
            .navigationTitle("Importa mazzo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }

                ToolbarItem(placement: .confirmationAction) {
                    importButton
                }
            }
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
                Text(verbatim: "Formati supportati:")
                    .font(.caption.weight(.semibold))
                Text("• PTCGL / Limitless  (es. \"4 Dreepy TWM 128\")")
                Text("• Lista italiana  (es. \"Pokémon: 23 / Allenatore: 29\")")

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
        .tint(PTLColors.accent)
    }

    @ViewBuilder
    private var importButton: some View {
        if case .loading = viewModel.state {
            ProgressView()
        } else if case .resolved = viewModel.state {
            Button("Salva") {
                Task { [weak viewModel] in
                    guard let viewModel else { return }
                    if let deck = await viewModel.saveDeck() {
                        onDeckImported(deck)
                        dismiss()
                    }
                }
            }
            .disabled(viewModel.isSaving)
        } else {
            Button("Importa") {
                Task { [weak viewModel] in await viewModel?.importDeck() }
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
        summarySection(deck: deck)
        cardsBySection(resolvedLines: resolvedLines, unresolvedLines: deck.unresolvedImportLines)

        if !issues.isEmpty {
            Section("Avvisi (\(issues.count))") {
                ForEach(Array(issues.enumerated()), id: \.offset) { _, issue in
                    nameMismatchRow(issue)
                }
            }
        }
    }

    private func summarySection(deck: Deck) -> some View {
        Section("Riepilogo") {
            LabeledContent("Carte risolte") {
                Text(verbatim: "\(deck.totalCardsCount)/60")
                    .foregroundStyle(
                        deck.totalCardsCount == 60 && deck.unresolvedImportLines.isEmpty
                            ? Color.primary : Color.orange
                    )
            }
            LabeledContent("Pokémon", value: "\(deck.pokemonCount)")
            LabeledContent("Trainer", value: "\(deck.trainerCount)")
            LabeledContent("Energia", value: "\(deck.energyCount)")

            if !deck.unresolvedImportLines.isEmpty {
                Label(
                    "\(deck.unresolvedImportLines.count) carte non trovate nel catalogo",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .foregroundStyle(.orange)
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
                Section(section.importDisplayName) {
                    ForEach(resolved, id: \.card.id) { line in
                        resolvedCardRow(line)
                    }

                    ForEach(Array(unresolved.enumerated()), id: \.offset) { _, line in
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
                Text(verbatim: "\(resolvedLine.card.setCode) \(resolvedLine.card.collectorNumber.full)")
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
                Text(verbatim: "\(line.setCode) \(line.collectorNumber) — non trovata")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
            Spacer()
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .font(.caption)
        }
    }

    @ViewBuilder
    private func nameMismatchRow(_ issue: DeckImportResolutionIssue) -> some View {
        if case let .nameMismatch(line, resolvedCardName) = issue {
            Label(
                "\"\(line.name)\" importato come \"\(resolvedCardName)\"",
                systemImage: "info.circle"
            )
            .foregroundStyle(.secondary)
            .font(.footnote)
        }
    }
}

private extension DeckSection {
    var importDisplayName: String {
        switch self {
        case .pokemon: "Pokémon"
        case .trainer: "Trainer"
        case .energy: "Energia"
        case .unknown: "Sconosciuto"
        }
    }
}
