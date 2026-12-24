import SwiftUI
import PokeTrainerLabDomain

struct MacWorkspaceView: View {
    @State private var model = MacWorkspaceModel()
    @State private var language: CardLanguage = .italian
    @State private var destination: MacWorkspaceModel.Destination?
    @State private var selectedCard: CardSummary?
    @State private var query = ""
    @State private var selectedDeck: Deck?
    @State private var deckCards: [CardSummary] = []
    @State private var deckError: String?

    var body: some View {
        Group {
            if model.loading {
                VStack(spacing: 16) {
                    ProgressView().controlSize(.large)
                    Text("Preparazione catalogo locale…").font(.title3.weight(.semibold))
                    Text("Il primo avvio importa lo stesso catalogo di iPhone.").foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityIdentifier("mac.catalog.loading")
            } else if let error = model.error {
                ContentUnavailableView {
                    Label("Catalogo non disponibile", systemImage: "exclamationmark.triangle")
                } description: { Text(error) } actions: {
                    Button("Riprova") { Task { await model.start(); chooseInitialSet() } }
                }
            } else {
                workspace
            }
        }
        .task { await model.start(); chooseInitialSet() }
    }

    private var workspace: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 230, ideal: 280, max: 365)
        } content: {
            content
                .navigationSplitViewColumnWidth(min: 360, ideal: 640)
        } detail: {
            inspector
                .navigationSplitViewColumnWidth(min: 265, ideal: 325, max: 460)
        }
        .navigationSplitViewStyle(.balanced)
        .task(id: destination) {
            selectedCard = nil
            selectedDeck = nil
            query = ""
            await model.load(destination)
        }
        .task(id: selectedDeck) {
            deckCards = []
            deckError = nil
            guard let selectedDeck else { return }
            do {
                let cards = try await model.deckCards(selectedDeck)
                try Task.checkCancellation()
                deckCards = cards
            } catch is CancellationError {} catch { deckError = error.localizedDescription }
        }
    }

    private var sidebar: some View {
        VStack(spacing: 8) {
            Picker("Catalogo", selection: $language) {
                Text("Internazionale").tag(CardLanguage.italian)
                Text("Giapponese").tag(CardLanguage.japanese)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .onChange(of: language) { _, _ in chooseInitialSet(force: true) }
            List(selection: $destination) {
                Section("Workspace") {
                    Label("Mazzi locali", systemImage: "square.stack.3d.up")
                        .tag(MacWorkspaceModel.Destination.decks)
                }
                ForEach(model.groups[language] ?? []) { group in
                    Section(group.series.name) {
                        ForEach(group.sets) { set in
                            HStack {
                                Text(set.name).lineLimit(1)
                                Spacer(minLength: 4)
                                Text(set.abbreviation).font(.caption).foregroundStyle(.secondary)
                            }
                            .tag(MacWorkspaceModel.Destination.expansion(set))
                            .accessibilityIdentifier("mac.set.\(set.code)")
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .accessibilityIdentifier("mac.sidebar")
            Text("\(model.counts[language.identifier] ?? 0, format: .number) record catalogo")
                .font(.caption).foregroundStyle(.secondary).padding(.bottom, 8)
        }
        .navigationTitle("Poké TrainerLab")
    }

    @ViewBuilder private var content: some View {
        if model.loadingSelection {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error = model.selectionError {
            ContentUnavailableView("Impossibile caricare", systemImage: "exclamationmark.triangle", description: Text(error))
        } else {
            switch destination {
            case let .expansion(set): expansion(set)
            case .decks: deckLibrary
            case nil: ContentUnavailableView("Seleziona un'espansione", systemImage: "rectangle.stack")
            }
        }
    }

    private var filteredCards: [CardSummary] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return model.cards }
        return model.cards.filter {
            $0.name.localizedStandardContains(text) || $0.collectorNumber.full.localizedStandardContains(text)
                || $0.illustrator?.localizedStandardContains(text) == true
        }
    }

    private func expansion(_ set: CardSet) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                Text(set.name).font(.largeTitle.bold()).lineLimit(2)
                Text("\(set.abbreviation) · \(filteredCards.count) stampe e varianti")
                    .foregroundStyle(.secondary).accessibilityIdentifier("mac.catalog.count")
            }.padding(24)
            Divider()
            if filteredCards.isEmpty {
                ContentUnavailableView("Nessun risultato", systemImage: "magnifyingglass")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 125, maximum: 184), spacing: 18)], spacing: 20) {
                        ForEach(filteredCards) { card in
                            Button { selectedCard = card } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    MacCardArtwork(images: card.images)
                                    Text(card.name).font(.subheadline.weight(.medium)).lineLimit(1)
                                    Text(card.collectorNumber.full).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                }
                                .padding(7)
                                .background(selectedCard?.id == card.id ? Color.accentColor.opacity(0.18) : Color.clear,
                                            in: RoundedRectangle(cornerRadius: 12))
                                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(selectedCard?.id == card.id ? Color.accentColor : .clear) }
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("mac.card.\(card.id)")
                        }
                    }.padding(18)
                }
            }
        }
        .searchable(text: $query, placement: .toolbar, prompt: "Cerca carte o artista")
        .navigationTitle(set.name)
    }

    private var deckLibrary: some View {
        Group {
            if model.decks.isEmpty {
                ContentUnavailableView("Nessun mazzo locale", systemImage: "square.stack.3d.up",
                                       description: Text("L'archivio Mac è separato. Importazione, editor e sincronizzazione saranno aggiunti nei prossimi passi."))
            } else {
                List(model.decks, selection: $selectedDeck) { deck in
                    VStack(alignment: .leading) {
                        Text(deck.name).font(.headline)
                        Text("\(deck.totalCardsCount)/60 carte").foregroundStyle(.secondary)
                    }.tag(deck)
                }
            }
        }.navigationTitle("Mazzi")
    }

    @ViewBuilder private var inspector: some View {
        if let card = selectedCard {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    MacCardArtwork(images: card.images, maximumDimension: 1000)
                        .frame(maxWidth: 270).frame(maxWidth: .infinity)
                    Text(card.name).font(.title.bold()).accessibilityIdentifier("mac.inspector.cardName")
                    Text("\(card.setAbbreviation) · \(card.collectorNumber.full)").foregroundStyle(.secondary)
                    Divider()
                    LabeledContent("Lingua", value: card.language.localizedName)
                    if let illustrator = card.illustrator { LabeledContent("Artista", value: illustrator) }
                    if let rarity = card.rarity { LabeledContent("Rarità", value: rarity.designation) }
                    if let foil = card.foil { LabeledContent("Finitura", value: foil.type) }
                    if let mark = card.regulationMark { LabeledContent("Regolamento", value: mark) }
                    if let actual = card.images.artworkLanguage, actual != card.language {
                        Label("Immagine \(actual.shortCode)", systemImage: "globe").font(.caption).foregroundStyle(.secondary)
                    }
                }.padding(24)
            }.navigationTitle("Carta")
        } else if let selectedDeck {
            List {
                Section(selectedDeck.name) {
                    Text("\(selectedDeck.totalCardsCount) / 60")
                    if let deckError { Text(deckError).foregroundStyle(.red) }
                    ForEach(selectedDeck.cards) { entry in
                        HStack {
                            Text("\(entry.quantity)×").monospacedDigit()
                            Text(deckCards.first(where: { $0.id == entry.variantID })?.name ?? entry.variantID)
                        }
                    }
                }
            }.navigationTitle("Mazzo")
        } else {
            ContentUnavailableView("Seleziona una carta", systemImage: "rectangle.portrait")
        }
    }

    private func chooseInitialSet(force: Bool = false) {
        guard force || destination == nil else { return }
        destination = model.groups[language]?.first?.sets.first.map(MacWorkspaceModel.Destination.expansion)
    }
}
