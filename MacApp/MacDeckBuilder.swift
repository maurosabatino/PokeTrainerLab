import SwiftUI
import PokeTrainerLabDomain

struct MacDeckBuilder: View {
    let model: MacWorkspaceModel
    let isNew: Bool
    let onClose: () -> Void
    @State private var session: DeckEditingSession
    @State private var catalog: [PokemonCard] = []
    @State private var query = ""
    @State private var results: [PokemonCard] = []
    @State private var selectedEntry: DeckCard?
    @State private var replacementCatalog: [PokemonCard] = []
    @State private var replacements: [DeckReplacementCandidate] = []
    @State private var replaceQuantity = 1
    @State private var ownedOnly = false
    @State private var saving = false
    @State private var searchLoading = false
    @State private var error: String?
    @State private var importing = false
    @State private var importText = ""
    @State private var confirmDiscard = false

    init(model: MacWorkspaceModel, deck: Deck, isNew: Bool, onClose: @escaping () -> Void) {
        self.model = model; self.isNew = isNew; self.onClose = onClose
        _session = State(initialValue: DeckEditingSession(deck: deck))
    }

    var body: some View {
        NavigationStack {
            HSplitView {
                search.frame(minWidth: 250, idealWidth: 300).background(.regularMaterial)
                canvas.frame(minWidth: 380, idealWidth: 610).background { MacStudioStage() }
                alternatives.frame(minWidth: 230, idealWidth: 290).background(.regularMaterial)
            }
            .navigationTitle("Deck Builder")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") {
                        if session.hasChanges { confirmDiscard = true } else { onClose() }
                    }
                }
                ToolbarItem { Button("Importa lista", systemImage: "square.and.arrow.down") { importing = true }.disabled(!session.draft.cards.isEmpty) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fine") { Task { await save() } }.disabled(saving)
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .task {
            do { catalog = try await model.fullDeckCards(session.draft) }
            catch { self.error = error.localizedDescription }
        }
        .task(id: query) {
            results = []; searchLoading = !query.isEmpty
            guard !query.isEmpty else { return }
            do {
                try await Task.sleep(for: .milliseconds(250))
                let matches = try await model.deckCatalog(query: query, deck: session.draft)
                try Task.checkCancellation(); results = matches; searchLoading = false
            } catch is CancellationError {} catch {
                if !Task.isCancelled { self.error = error.localizedDescription; searchLoading = false }
            }
        }
        .task(id: selectedEntry) {
            replacementCatalog = []; replacements = []; replaceQuantity = 1
            guard let selectedEntry else { return }
            do {
                let (cards, candidates) = try await model.replacement(for: selectedEntry, deck: session.draft)
                try Task.checkCancellation(); replacementCatalog = cards; replacements = candidates
            } catch is CancellationError {} catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
        .confirmationDialog("Annullare le modifiche al mazzo?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Scarta modifiche", role: .destructive, action: onClose)
            Button("Continua", role: .cancel) {}
        }
        .sheet(isPresented: $importing) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Importa mazzo da TCG Live o Limitless").font(.title2.bold())
                TextEditor(text: $importText).font(.system(.body, design: .monospaced)).frame(minHeight: 300)
                    .border(.secondary.opacity(0.2))
                HStack {
                    Button("Annulla") { importing = false }
                    Spacer()
                    Button("Importa nella bozza") {
                        Task {
                            do {
                                let (deck, issueCount) = try await model.importDeck(text: importText, into: session.draft)
                                session.update(deck); catalog = try await model.fullDeckCards(deck); importing = false
                                if issueCount > 0 { error = "\(issueCount) segnalazioni di importazione. Verifica le righe non risolte e i dati importati." }
                            } catch { self.error = error.localizedDescription }
                        }
                    }.buttonStyle(.borderedProminent).disabled(importText.isEmpty)
                }
            }.padding(24).frame(minWidth: 510)
        }
        .alert("Deck Builder", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
    }

    private var search: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Aggiungi carte").font(.headline)
            TextField("Cerca carte legali", text: $query).textFieldStyle(.roundedBorder)
            Toggle("Solo possedute", isOn: $ownedOnly)
            Text("Standard · Internazionale").font(.caption).foregroundStyle(.secondary)
            if searchLoading { ProgressView() }
            List(results.filter { !ownedOnly || model.copies(CardSummary(card: $0)) > 0 }) { card in
                HStack {
                    MacCardThumbnail(card: CardSummary(card: card), maximumDimension: 150).frame(width: 42, height: 58)
                    VStack(alignment: .leading) {
                        Text(card.name).lineLimit(1)
                        Text(CardPrintingPresentation.railTitle(for: card, among: results)).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        Text("\(model.copies(CardSummary(card: card))) possedute").font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button { add(card) } label: { Image(systemName: "plus.circle") }
                        .buttonStyle(.plain)
                        .disabled(!EditDeckCardsUseCase().canAddCopy(of: card, to: session.draft))
                }
            }.listStyle(.plain)
        }.padding(16)
    }

    private var canvas: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                TextField("Nome del mazzo", text: Binding(get: { session.draft.name }, set: { name in
                    var deck = session.draft; deck.name = name; session.update(deck)
                })).font(.title2.bold()).textFieldStyle(.plain)
                Spacer()
                Text("\(session.draft.totalCardsCount)/60").font(.title2.monospacedDigit().bold())
                    .foregroundStyle(session.draft.totalCardsCount == 60 ? Color.green : Color.secondary)
            }
            ProgressView(value: Double(min(60, session.draft.totalCardsCount)), total: 60)
            ScrollView {
                VStack(alignment: .leading, spacing: 21) {
                    ForEach([DeckSection.pokemon, .trainer, .energy, .unknown], id: \.self) { section in
                        let entries = session.draft.cards.filter { $0.section == section }
                        if !entries.isEmpty {
                            Text("\(sectionTitle(section)) · \(entries.reduce(0) { $0 + $1.quantity })").font(.headline)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 106, maximum: 142), spacing: 12)], spacing: 14) {
                                ForEach(entries) { entry in deckTile(entry) }
                            }
                        }
                    }
                    if !session.draft.unresolvedImportLines.isEmpty {
                        Text("Righe da risolvere").font(.headline).foregroundStyle(.orange)
                        ForEach(Array(session.draft.unresolvedImportLines.enumerated()), id: \.offset) { _, line in
                            Text("\(line.quantity)× \(line.name) \(line.setCode) \(line.collectorNumber)").font(.caption)
                        }
                    }
                    if session.draft.cards.isEmpty { ContentUnavailableView("Il mazzo è vuoto", systemImage: "square.stack.3d.up", description: Text("Cerca una carta e aggiungila oppure importa una lista.")) }
                }.padding(.vertical, 8)
            }
        }.padding(20)
    }

    private func deckTile(_ entry: DeckCard) -> some View {
        let card = catalog.first { $0.id == entry.variantID }
        return VStack(alignment: .leading, spacing: 5) {
            if let card {
                MacCardThumbnail(card: CardSummary(card: card), maximumDimension: 250)
                Text(card.name).font(.caption.weight(.medium)).lineLimit(1)
                Text("\(CardPrintingPresentation.identifier(for: card, short: true)) · \(model.copies(CardSummary(card: card))) poss.")
                    .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            } else { Text(entry.variantID).font(.caption).lineLimit(2) }
            HStack {
                Button { quantity(entry, delta: -1) } label: { Image(systemName: "minus.circle") }.buttonStyle(.plain)
                Spacer()
                Text("\(entry.quantity)×").font(.headline.monospacedDigit())
                Spacer()
                Button { quantity(entry, delta: 1) } label: { Image(systemName: "plus.circle") }.buttonStyle(.plain)
                    .disabled(!EditDeckCardsUseCase().canIncrement(entry, in: session.draft, catalog: catalog))
            }.padding(5)
        }
        .padding(6).background(selectedEntry?.id == entry.id ? Color.accentColor.opacity(0.19) : Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
        .contentShape(Rectangle()).onTapGesture { selectedEntry = entry }
        .contextMenu { Button("Sostituisci stampa") { selectedEntry = entry }; Button("Rimuovi", role: .destructive) { edit(.remove(variantID: entry.variantID)) } }
    }

    private var alternatives: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Ristampe alternative").font(.headline)
            if let entry = selectedEntry {
                Text("Sostituisci solo copie equivalenti e legali.").font(.caption).foregroundStyle(.secondary)
                Stepper("Quantità: \(replaceQuantity)", value: $replaceQuantity, in: 1...max(1, entry.quantity))
                List(replacements) { candidate in
                    HStack {
                        MacCardThumbnail(card: CardSummary(card: candidate.card), maximumDimension: 150).frame(width: 48, height: 64)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(CardPrintingPresentation.identifier(for: candidate.card, short: true)).font(.headline)
                            Text(CardPrintingPresentation.finishLabel(for: candidate.card) ?? "—").font(.caption)
                            Text("\(candidate.availableOwnedCopies ?? 0) disponibili").font(.caption2).foregroundStyle(.secondary)
                            Button("Sostituisci") { replace(entry, with: candidate) }.disabled(candidate.maximumQuantity < replaceQuantity)
                        }
                    }
                }.listStyle(.plain)
            } else {
                ContentUnavailableView("Seleziona una carta", systemImage: "arrow.left.arrow.right", description: Text("Le stampe possedute vengono mostrate per prime."))
            }
            Spacer()
        }.padding(16)
    }

    private func sectionTitle(_ section: DeckSection) -> String {
        switch section { case .pokemon: "Pokémon"; case .trainer: "Allenatori"; case .energy: "Energie"; case .unknown: "Altro" }
    }
    private func add(_ card: PokemonCard) {
        if !catalog.contains(where: { $0.id == card.id }) { catalog.append(card) }
        edit(.add(card: card))
    }
    private func quantity(_ entry: DeckCard, delta: Int) { edit(.setQuantity(variantID: entry.variantID, quantity: entry.quantity + delta)) }
    private func edit(_ change: DeckCardEdit) {
        switch EditDeckCardsUseCase().execute(deck: session.draft, edit: change, catalog: catalog) {
        case let .updated(deck):
            session.update(deck)
            if let selectedEntry { self.selectedEntry = deck.cards.first { $0.id == selectedEntry.id } }
        case .copyLimitReached: error = "Limite di copie raggiunto."
        case .unsupportedCatalog: error = "Carta non ammessa nel catalogo internazionale."
        case .cardNotInDeck: error = "Carta non presente nella bozza."
        }
    }
    private func replace(_ entry: DeckCard, with candidate: DeckReplacementCandidate) {
        let legality = DeckPrintingLegality(format: .standard, catalog: replacementCatalog)
        let result = ReplaceDeckPrintingUseCase().execute(deck: session.draft, sourceID: entry.id, targetID: candidate.id,
            quantity: replaceQuantity, catalog: replacementCatalog, legality: legality)
        if case let .updated(deck) = result {
            if !catalog.contains(where: { $0.id == candidate.id }) { catalog.append(candidate.card) }
            session.update(deck); selectedEntry = deck.cards.first { $0.variantID == candidate.id }
        } else { error = "Sostituzione non consentita." }
    }
    private func save() async {
        saving = true; defer { saving = false }
        do { try await model.save(session, new: isNew); onClose() }
        catch { self.error = error.localizedDescription }
    }
}
