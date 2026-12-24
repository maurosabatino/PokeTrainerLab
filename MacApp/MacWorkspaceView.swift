import PokeTrainerLabData
import SwiftUI
import UniformTypeIdentifiers
import PokeTrainerLabDomain

enum MacCatalogLayout: String, CaseIterable {
    case grid, list, binder
    var title: String {
        switch self { case .grid: "Griglia"; case .list: "Lista"; case .binder: "Binder" }
    }
    var icon: String {
        switch self { case .grid: "square.grid.2x2"; case .list: "list.bullet"; case .binder: "book.closed" }
    }
}

struct MacGlassControls: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content.glassEffect(.regular, in: .capsule)
        } else {
            content.background(.regularMaterial, in: Capsule())
        }
    }
}

struct MacWorkspaceView: View {
    let pushDelegate: MacUserDataPushDelegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var cloudRefreshTask: Task<Void, Never>?
    @State private var model = MacWorkspaceModel()
    @State private var artworkCache = MacArtworkCache()
    @State private var destination: MacWorkspaceModel.Destination? = .home
    @State private var selectedCard: CardSummary?
    @State private var selectedPocket: PocketCard?
    @State private var detailOpen = false
    @State private var query = ""
    @State private var selectedDeck: Deck?
    @State private var deckEditor: Deck?
    @State private var newDeck = false
    @State private var showingCloudPreview = false
    @State private var didRunProbe = false
    @State private var pickingImport = false
    @State private var importPlan: CollectionImportPlan?
    @State private var preparingImport = false
    @State private var expandedSidebarGroups: Set<String> = ["language.it-IT"]
    @AppStorage("mac.layout") private var layout = MacCatalogLayout.grid
    @AppStorage("mac.density") private var density = 156.0
    @AppStorage("mac.ownershipFilter") private var ownershipFilter = 0
    @AppStorage("mac.grayMissing") private var grayMissing = false
    @AppStorage("mac.cardmarketEnabled") private var cardmarketEnabled = true

    var body: some View {
        Group {
            if model.loading {
                VStack(spacing: 16) {
                    ProgressView().controlSize(.large)
                    Text("Preparazione catalogo locale…").font(.title3.weight(.semibold))
                    Text("Catalogo condiviso con iPhone.").foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityIdentifier("mac.catalog.loading")
            } else if let error = model.error {
                ContentUnavailableView {
                    Label("Catalogo non disponibile", systemImage: "exclamationmark.triangle")
                } description: { Text(error) } actions: { Button("Riprova") { Task { await model.start() } } }
            } else if let deckEditor {
                MacDeckBuilder(model: model, deck: deckEditor, isNew: newDeck) {
                    self.deckEditor = nil
                }
            } else if detailOpen, let card = selectedCard {
                MacFullCardDetail(model: model, selected: card, cardmarket: cardmarketEnabled,
                                  previous: previousCard, next: nextCard,
                                  position: position, onSelect: { selectedCard = $0 }, onClose: { detailOpen = false })
            } else { workspace }
        }
        .fileImporter(isPresented: $pickingImport, allowedContentTypes: [.commaSeparatedText]) { result in
            Task {
                preparingImport = true; defer { preparingImport = false }
                do { importPlan = try await model.prepareCollectionImport(url: result.get()) }
                catch { model.selectionError = error.localizedDescription }
            }
        }
        .sheet(isPresented: Binding(get: { importPlan != nil }, set: { if !$0 { importPlan = nil } })) {
            if let plan = importPlan {
                VStack(alignment: .leading, spacing: 15) {
                    Text("Anteprima importazione Dex").font(.title2.bold())
                    Text("\(plan.ownerships.count) varianti · \(plan.copiesCount) copie · \(plan.issues.count) anomalie")
                    Text("L’importazione unisce le quantità senza cancellare quelle già presenti.").foregroundStyle(.secondary)
                    if !plan.syntheticVariantIDs.isEmpty {
                        Text("\(plan.syntheticVariantIDs.count) finiture sintetiche dichiarate dal file Dex").foregroundStyle(.orange)
                    }
                    if !plan.issues.isEmpty {
                        List(plan.issues) { issue in
                            VStack(alignment: .leading) { Text(issue.name); Text(issue.detail).font(.caption).foregroundStyle(.secondary) }
                        }.frame(height: 200)
                    }
                    HStack {
                        Button("Annulla") { importPlan = nil }
                        Spacer()
                        Button("Importa") {
                            Task {
                                do { try await model.applyCollectionImport(plan); importPlan = nil }
                                catch { model.selectionError = error.localizedDescription }
                            }
                        }.buttonStyle(.borderedProminent).disabled(model.writing)
                    }
                }.padding(24).frame(minWidth: 480)
            }
        }
        .environment(\.macArtworkCache, artworkCache)
        .sheet(isPresented: $showingCloudPreview) {
            MacCloudPreviewView(model: model)
                .interactiveDismissDisabled(model.cloudBusy)
        }
        .task {
            await model.start()
            // Diagnostic entry points deliberately remain read-only unless explicitly opted in.
            let args = ProcessInfo.processInfo.arguments
            if (args.contains("--icloud-readonly-preview") || args.contains("--icloud-normalize-ownership") || args.contains("--icloud-enable-sync")), !didRunProbe {
                didRunProbe = true
                showingCloudPreview = true
                await model.prepareCloudPreview()
                if args.contains("--icloud-normalize-ownership"), model.cloudPlan?.report.legacyOwnershipAliases ?? 0 > 0 {
                    await model.normalizeCloudOwnershipAliases()
                }
                if args.contains("--icloud-enable-sync"), model.cloudCanEnableSync, !model.cloudSyncEnabled {
                    await model.syncCloudUserData(enable: true)
                }
            } else if !args.contains("--icloud-readonly-preview")
                        && !args.contains("--icloud-normalize-ownership")
                        && !args.contains("--icloud-enable-sync") {
                await model.runAutomaticSync(pushDelegate: pushDelegate)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { NotificationCenter.default.post(name: .userDataRemoteHint, object: nil) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .userDataSyncStatusChanged).receive(on: DispatchQueue.main)) { _ in
            Task {
                await model.refreshCloudStatus()
                model.configurePush(pushDelegate)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .userDataSyncDidApply).receive(on: DispatchQueue.main)) { _ in
            cloudRefreshTask?.cancel()
            cloudRefreshTask = Task {
                await model.refreshCloudProjection(destination: destination)
                guard !Task.isCancelled else { return }
                if let id = selectedDeck?.id { selectedDeck = model.decks.first { $0.id == id } }
            }
        }
        .task(id: destination) {
            cloudRefreshTask?.cancel()
            selectedCard = nil; selectedDeck = nil; selectedPocket = nil; query = ""
            await model.load(destination)
        }
        .alert("Operazione non riuscita", isPresented: Binding(get: { model.selectionError != nil }, set: { if !$0 { model.selectionError = nil } })) {
            Button("OK") { model.selectionError = nil }
        } message: { Text(model.selectionError ?? "") }
    }

    /// Native inspector is independent of the two navigation columns.
    /// No selected physical/digital card means no third column at all.
    private var inspectorPresented: Binding<Bool> {
        Binding(get: { selectedCard != nil || selectedPocket != nil }, set: { visible in
            if !visible { closeInspector() }
        })
    }

    private func closeInspector() {
        selectedCard = nil
        selectedPocket = nil
    }

    private var workspace: some View {
        NavigationSplitView {
            sidebar.navigationSplitViewColumnWidth(min: 205, ideal: 238, max: 320)
        } detail: {
            content.background { MacStudioStage() }
        }
        .navigationSplitViewStyle(.balanced)
        .inspector(isPresented: inspectorPresented) {
            inspector
                .background(.regularMaterial)
                .inspectorColumnWidth(min: 290, ideal: 355, max: 490)
        }
        .toolbar {
            if destination == .collection {
                ToolbarItem { Button("Importa Dex", systemImage: "square.and.arrow.down") { pickingImport = true }.disabled(preparingImport) }
            }
            if selectedCard != nil {
                ToolbarItem { Button { detailOpen = true } label: { Label("Apri dettaglio", systemImage: "arrow.up.left.and.arrow.down.right") } }
            }
            if selectedCard != nil || selectedPocket != nil {
                ToolbarItem {
                    Button(action: closeInspector) { Label("Chiudi inspector", systemImage: "sidebar.right") }
                        .help("Chiudi il dettaglio laterale").accessibilityIdentifier("mac.inspector.close")
                }
            }
        }
    }

    private var sidebar: some View {
        MacWorkspaceSidebar(model: model, destination: $destination, expandedSidebarGroups: $expandedSidebarGroups)
    }

    @ViewBuilder private var content: some View {
        if model.loadingSelection {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            switch destination {
            case let .expansion(set): expansion(set)
            case .collection: collection
            case .decks: deckLibrary
            case .pocket: pocketContent
            case .market: collection
            default: home
            }
        }
    }

    private var filteredCards: [MacPrinting] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let reference = CardPrintingSearchReference(term).flatMap { candidate in
            model.cards.contains { candidate.matchesSet(code: $0.representative.setCode, abbreviation: $0.representative.setAbbreviation) } ? candidate : nil
        }
        return model.cards.filter { group in
            let card = group.representative
            let owned = group.variants.contains { model.copies($0) > 0 }
            return (ownershipFilter == 0 || (ownershipFilter == 1 ? owned : !owned))
                && (reference.map { $0.matches(card) } ?? (term.isEmpty || card.name.localizedStandardContains(term)
                    || card.collectorNumber.full.localizedStandardContains(term)
                    || card.setAbbreviation.localizedStandardContains(term)
                    || card.illustrator?.localizedStandardContains(term) == true))
        }
    }

    private var currentIndex: Int? {
        guard let selectedCard else { return nil }
        return filteredCards.firstIndex { $0.id == CardPrintingIdentity(summary: selectedCard) }
    }
    private var previousCard: CardSummary? { currentIndex.flatMap { $0 > 0 ? filteredCards[$0 - 1].representative : nil } }
    private var nextCard: CardSummary? { currentIndex.flatMap { $0 + 1 < filteredCards.count ? filteredCards[$0 + 1].representative : nil } }
    private var position: String { currentIndex.map { "\($0 + 1) / \(filteredCards.count)" } ?? "—" }

    private func expansion(_ set: CardSet) -> some View {
        let owned = model.cards.filter { $0.variants.contains { model.copies($0) > 0 } }.count
        let variants = model.cards.reduce(0) { $0 + $1.variants.count }
        return VStack(alignment: .leading, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 20) {
                    expansionIdentity(set)
                    Spacer(minLength: 12)
                    Divider().frame(height: 74)
                    expansionStatistics(owned: owned, total: model.cards.count, variants: variants,
                                        expected: set.expectedCardCount)
                }
                VStack(alignment: .leading, spacing: 14) {
                    expansionIdentity(set)
                    expansionStatistics(owned: owned, total: model.cards.count, variants: variants,
                                        expected: set.expectedCardCount)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
            Divider()
            browser
        }
        .searchable(text: $query, placement: .toolbar, prompt: "Cerca carte o artista")
        .navigationTitle(set.name)
    }

    private func expansionIdentity(_ set: CardSet) -> some View {
        HStack(spacing: 16) {
            MacRemoteArtwork(candidates: set.brandingURLCandidates, maximumDimension: 400, placeholder: "rectangle.stack")
                .frame(width: 112, height: 64)
            VStack(alignment: .leading, spacing: 6) {
                Text(set.name).font(.title2.weight(.semibold)).lineLimit(2)
                HStack(spacing: 7) {
                    Text(set.abbreviation).font(.caption.weight(.semibold)).monospacedDigit()
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                    Text([set.releaseDate, set.legalStandard ? "Standard" : nil].compactMap { $0 }.joined(separator: " · "))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func expansionStatistics(owned: Int, total: Int, variants: Int, expected: Int) -> some View {
        HStack(spacing: 15) {
            MacStudioProgressRing(owned: owned, total: max(1, total))
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 14) {
                    MacStudioMetric(title: "Carte", value: total)
                    MacStudioMetric(title: "Possedute", value: owned)
                    MacStudioMetric(title: "Finiture", value: variants)
                }
                if expected > 0 {
                    Text("Checklist dichiarata: \(expected)").font(.caption2).foregroundStyle(.secondary)
                }
            }.fixedSize()
        }
    }

    private var collection: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                Text(destination == .market ? "Mercato" : "La mia collezione").font(.title2.weight(.semibold))
                Text("Archivio Mac locale · \(model.ownership.values.reduce(0) { $0 + $1.copiesCount }) copie")
                    .foregroundStyle(.secondary)
            }.padding(24)
            Divider()
            browser
        }
        .searchable(text: $query, placement: .toolbar, prompt: "Cerca carte o artista")
        .navigationTitle(destination == .market ? "Mercato" : "Collezione")
    }

    private var browser: some View {
        VStack(spacing: 10) {
            HStack(spacing: 14) {
                Picker("Vista", selection: $layout) {
                    ForEach(MacCatalogLayout.allCases, id: \.self) { item in Label(item.title, systemImage: item.icon).tag(item) }
                }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: 235)
                Spacer(minLength: 4)
                Menu {
                    Picker("Possesso", selection: $ownershipFilter) {
                        Text("Tutte").tag(0); Text("Possedute").tag(1); Text("Mancanti").tag(2)
                    }
                    Toggle("Ingrigisci mancanti", isOn: $grayMissing)
                    Toggle("Prezzi Cardmarket", isOn: $cardmarketEnabled)
                } label: { Label("Filtri", systemImage: "line.3.horizontal.decrease") }
                if layout != .list {
                    HStack(spacing: 6) {
                        Image(systemName: "square.grid.3x3").font(.caption).foregroundStyle(.secondary)
                        Slider(value: $density, in: 105...225).frame(width: 86)
                            .accessibilityLabel("Dimensione carte")
                        Image(systemName: "square.grid.2x2").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }.padding(.horizontal, 20).padding(.vertical, 8)
            HStack {
                Text("\(filteredCards.count) risultati").font(.caption).foregroundStyle(.secondary)
                    .accessibilityIdentifier("mac.catalog.count")
                Spacer()
            }.padding(.horizontal, 24)
            if filteredCards.isEmpty {
                ContentUnavailableView("Nessuna carta", systemImage: "rectangle.stack")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if layout == .list {
                Table(filteredCards, selection: Binding<CardPrintingIdentity?>(get: {
                    selectedCard.map(CardPrintingIdentity.init(summary:))
                }, set: { identity in selectedCard = filteredCards.first { $0.id == identity }?.representative })) {
                    TableColumn("Carta") { group in
                        HStack(spacing: 8) {
                            MacCardThumbnail(card: group.representative, maximumDimension: 100).frame(width: 32, height: 44)
                            Text(group.representative.name).lineLimit(1)
                        }.onTapGesture(count: 2) { open(group.representative) }
                    }
                    TableColumn("Numero") { Text($0.representative.collectorNumber.full).monospacedDigit() }.width(min: 55, ideal: 80)
                    TableColumn("Set") { Text($0.representative.setAbbreviation) }.width(min: 40, ideal: 65)
                    TableColumn("Copie") { group in Text(group.variants.reduce(0) { $0 + model.copies($1) }.formatted()) }.width(55)
                }
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: density, maximum: density + 40), spacing: 20)], spacing: 22) {
                        ForEach(filteredCards) { group in tile(group) }
                    }.padding(24)
                }.background(layout == .binder ? Color.black.opacity(0.12) : .clear)
            }
        }.padding(.top, 5)
    }

    private func tile(_ group: MacPrinting) -> some View {
        let card = group.representative
        let copies = group.variants.reduce(0) { $0 + model.copies($1) }
        let selected = selectedCard.map { CardPrintingIdentity(summary: $0) == group.id } ?? false
        return Button { selectedCard = card } label: {
            MacStudioCardTile(card: card, copies: copies, selected: selected,
                              dimmed: (layout == .binder || grayMissing) && copies == 0)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(TapGesture(count: 2).onEnded { open(card) })
        .contextMenu { Button("Apri dettaglio") { open(card) } }
        .accessibilityIdentifier("mac.card.\(card.id)")
    }

    private func open(_ card: CardSummary) { selectedCard = card; detailOpen = true }

    private var home: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("La tua raccolta").font(.largeTitle.weight(.semibold))
                    Text("Esplora il catalogo, organizza le carte e prepara i tuoi mazzi.")
                        .foregroundStyle(.secondary)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 205))], spacing: 16) {
                    dashboardTile("Carte internazionali", value: model.counts[CardLanguage.italian.identifier] ?? 0, icon: "globe.europe.africa")
                    dashboardTile("Carte giapponesi", value: model.counts[CardLanguage.japanese.identifier] ?? 0, icon: "globe.asia.australia")
                    dashboardTile("Copie in collezione", value: model.ownership.values.reduce(0) { $0 + $1.copiesCount }, icon: "books.vertical")
                    dashboardTile("Mazzi locali", value: model.decks.count, icon: "square.stack.3d.up")
                }
                Text("Inizia a esplorare").font(.title2.bold())
                ForEach(model.groups[.italian]?.first?.sets.prefix(5).map { $0 } ?? []) { set in
                    Button { openExpansion(set) } label: {
                        HStack(spacing: 14) {
                            MacRemoteArtwork(candidates: set.brandingURLCandidates).frame(width: 90, height: 42)
                            Text(set.name); Spacer(); Image(systemName: "chevron.right")
                        }.padding(8).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityIdentifier("mac.home.set.\(set.code)")
                }
                Button("iCloud · Mazzi e collezione", systemImage: "icloud.and.arrow.down") {
                    showingCloudPreview = true
                }.buttonStyle(.borderedProminent)
                Text("\(model.cloudSyncStatusText). Altri dati restano locali.").font(.caption).foregroundStyle(.secondary)
            }.padding(28)
        }.navigationTitle("Home")
    }
    private func openExpansion(_ set: CardSet) {
        // Reveal the destination before selecting it in the native source list.
        let language = set.language.identifier
        expandedSidebarGroups.insert("language.\(language)")
        expandedSidebarGroups.insert("series.\(language).\(set.seriesID)")
        destination = .expansion(set)
    }

    private func dashboardTile(_ title: String, value: Int, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon).foregroundStyle(.secondary)
            Text(value.formatted()).font(.largeTitle.weight(.semibold)).monospacedDigit()
        }.frame(maxWidth: .infinity, alignment: .leading).padding(18)
            .modifier(MacStudioPanel())
    }

    private var deckLibrary: some View {
        VStack(alignment: .leading) {
            HStack {
                Text("Mazzi").font(.title2.weight(.semibold))
                Spacer()
                Button("Nuovo mazzo", systemImage: "plus") {
                    newDeck = true; deckEditor = Deck(name: "Nuovo mazzo")
                }.buttonStyle(.borderedProminent)
            }.padding(20)
            if model.decks.isEmpty {
                ContentUnavailableView("Nessun mazzo locale", systemImage: "square.stack.3d.up",
                                       description: Text("Crea il tuo primo mazzo nel Deck Builder."))
            } else {
                List(model.decks, selection: $selectedDeck) { deck in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(deck.name).font(.headline)
                            Text("\(deck.totalCardsCount)/60 carte").foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Modifica") { newDeck = false; deckEditor = deck }
                    }.tag(deck)
                }
            }
        }.navigationTitle("Mazzi")
    }

    @ViewBuilder private var pocketContent: some View {
        if let set = model.pocketSet {
            VStack(alignment: .leading) {
                HStack {
                    MacRemoteArtwork(candidates: set.logoCandidates).frame(width: 120, height: 65)
                    VStack(alignment: .leading) {
                        Text(set.name).font(.title2.weight(.semibold))
                        Text("\(set.code) · \(set.cardCount) carte digitali").foregroundStyle(.secondary)
                    }
                }.padding(20)
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: density), spacing: 14)], spacing: 14) {
                        ForEach(set.cards.filter { query.isEmpty || $0.name.localizedStandardContains(query) || $0.numberLabel == query }) { card in
                            Button { selectedPocket = card } label: {
                                VStack {
                                    MacRemoteArtwork(candidates: card.imageCandidates).aspectRatio(63 / 88, contentMode: .fit)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                        .shadow(color: .black.opacity(0.18), radius: 5, y: 3)
                                    Text("\(card.numberLabel) · \(card.name)").font(.caption).lineLimit(1)
                                }
                            }.buttonStyle(.plain).padding(5)
                        }
                    }.padding(20)
                }
            }.searchable(text: $query).navigationTitle(set.name)
        } else { ContentUnavailableView("Set Pocket non disponibile", systemImage: "iphone") }
    }

    @ViewBuilder private var inspector: some View {
        if let card = selectedCard {
            MacCardInspector(model: model, selected: card, cardmarket: cardmarketEnabled,
                             onSelect: { selectedCard = $0 }, onOpen: { detailOpen = true }, onClose: closeInspector)
        } else if let card = selectedPocket {
            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    MacRemoteArtwork(candidates: card.imageCandidates, maximumDimension: 1000).frame(maxWidth: 260)
                    Text(card.name).font(.title.bold())
                    if let type = card.cardType { LabeledContent("Tipo", value: type) }
                    if let health = card.health { LabeledContent("PS", value: health.formatted()) }
                    LabeledContent("Rarità", value: card.rarityLabel)
                    LabeledContent("Pacchetti", value: card.packs.joined(separator: ", "))
                    Text("Catalogo digitale Pocket").foregroundStyle(.secondary)
                }.padding(20)
            }
        } else if let deck = selectedDeck {
            VStack {
                Text(deck.name).font(.title.bold())
                Text("\(deck.totalCardsCount)/60 carte")
                Button("Apri Deck Builder") { newDeck = false; deckEditor = deck }.buttonStyle(.borderedProminent)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ContentUnavailableView("Seleziona una carta", systemImage: "rectangle.portrait")
        }
    }
}
