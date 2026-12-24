import SwiftUI
import PokeTrainerLabDomain

enum MacDetailTab: String, CaseIterable {
    case overview = "Panoramica", game = "Gioco", collection = "Collezione", market = "Mercato", printings = "Stampe e varianti"
}

struct MacEnergySymbols: View {
    let types: [EnergyType]
    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(types.enumerated()), id: \.offset) { _, type in
                if type == .unknown {
                    Image(systemName: "questionmark.circle").font(.caption)
                } else {
                    Image("energy-\(type.rawValue)").resizable().scaledToFit().frame(width: 19, height: 19)
                        .accessibilityLabel(type.rawValue)
                }
            }
        }
    }
}

struct MacCardInspector: View {
    let model: MacWorkspaceModel
    let selected: CardSummary
    let cardmarket: Bool
    let onSelect: (CardSummary) -> Void
    let onOpen: () -> Void
    let onClose: () -> Void
    @State private var detail: MacWorkspaceModel.Detail?
    @State private var failure: String?
    @State private var tab = MacDetailTab.collection

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Dettaglio carta").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    Spacer()
                    Button(action: onOpen) { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                        .help("Apri dettaglio completo")
                    Button(action: onClose) { Image(systemName: "xmark") }
                        .help("Chiudi inspector")
                }
                ZStack {
                    GeometryReader { geo in
                        MacCardArtwork(images: selected.images, maximumDimension: 120)
                            .frame(width: geo.size.width, height: geo.size.height)
                            .scaleEffect(1.35)
                            .blur(radius: 40)
                            .opacity(0.36)
                            .overlay(.regularMaterial.opacity(0.25))
                            .clipped()
                    }.allowsHitTesting(false).accessibilityHidden(true)
                    MacOpticalCard(card: selected)
                        .frame(maxWidth: 250).padding(22)
                        .onTapGesture(count: 2, perform: onOpen)
                }
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                VStack(alignment: .leading, spacing: 5) {
                    Text(selected.name).font(.title2.weight(.semibold))
                        .accessibilityIdentifier("mac.inspector.cardName")
                    Text("\(selected.setAbbreviation) · \(selected.collectorNumber.full)")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if let detail, let mark = CardPrintingPresentation.raritySymbol(for: detail.card) {
                        HStack(spacing: 5) {
                            CardRarityMark(symbol: mark)
                            Text(CardPrintingPresentation.rarityLabel(for: detail.card) ?? detail.card.rarity?.designation ?? "—")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                Button("Apri dettaglio completo", systemImage: "arrow.up.left.and.arrow.down.right", action: onOpen)
                    .buttonStyle(.bordered).frame(maxWidth: .infinity)
                Picker("Sezione", selection: $tab) {
                    Text("Stampe").tag(MacDetailTab.printings); Text("Collezione").tag(MacDetailTab.collection)
                    Text("Gioco").tag(MacDetailTab.game); Text("Mercato").tag(MacDetailTab.market)
                }.pickerStyle(.segmented).labelsHidden()
                if let detail {
                    MacDetailPanels(model: model, detail: detail, tab: tab, onSelect: onSelect)
                } else if let failure {
                    Text(failure).foregroundStyle(.secondary)
                } else { ProgressView() }
            }.padding(18)
        }
        .navigationTitle("Carta")
        .task(id: selected) { await load() }
        .onChange(of: cardmarket) { _, _ in Task { await load() } }
    }

    private func load() async {
        detail = nil; failure = nil
        do {
            let result = try await model.detail(for: selected, cardmarket: cardmarket)
            try Task.checkCancellation(); detail = result
        } catch is CancellationError {} catch { if !Task.isCancelled { failure = error.localizedDescription } }
    }
}

struct MacFullCardDetail: View {
    let model: MacWorkspaceModel
    let selected: CardSummary
    let cardmarket: Bool
    let previous: CardSummary?
    let next: CardSummary?
    let position: String
    let onSelect: (CardSummary) -> Void
    let onClose: () -> Void
    @State private var detail: MacWorkspaceModel.Detail?
    @State private var failure: String?
    @State private var tab = MacDetailTab.overview
    @State private var foil = true
    @State private var zoom: CGFloat = 1
    @State private var artworkOnly = false

    var body: some View {
        NavigationStack {
            HSplitView {
                lens.frame(minWidth: 330, idealWidth: 510)
                if !artworkOnly {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            HStack(alignment: .top) {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(selected.name).font(.largeTitle.bold())
                                        .accessibilityIdentifier("mac.detail.card.\(selected.id)")
                                    Text("\(selected.setAbbreviation) · \(selected.collectorNumber.full)").foregroundStyle(.secondary)
                                    if let detail {
                                        HStack(spacing: 8) {
                                            if let mark = CardPrintingPresentation.raritySymbol(for: detail.card) { CardRarityMark(symbol: mark) }
                                            Text(CardPrintingPresentation.rarityLabel(for: detail.card) ?? detail.card.rarity?.designation ?? "—")
                                            Text(CardPrintingPresentation.finishLabel(for: detail.card) ?? detail.card.foil?.type ?? "—")
                                            Text(detail.card.language.shortCode)
                                        }.font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                MacCopyCounter(model: model, card: selected)
                            }
                            Picker("Sezione", selection: $tab) {
                                ForEach(MacDetailTab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                            }.pickerStyle(.segmented).labelsHidden()
                            if let detail {
                                MacDetailPanels(model: model, detail: detail, tab: tab, onSelect: onSelect, wide: true)
                            } else if let failure { ContentUnavailableView("Dettaglio non disponibile", systemImage: "exclamationmark.triangle", description: Text(failure)) }
                            else { ProgressView().frame(maxWidth: .infinity) }
                        }.padding(24)
                    }.frame(minWidth: 430, idealWidth: 680)
                }
            }
            .navigationTitle(selected.name)
            .toolbar {
                ToolbarItem(placement: .navigation) {
                    Button(action: onClose) { Label("Indietro", systemImage: "chevron.left") }
                        .keyboardShortcut(.escape, modifiers: [])
                }
                ToolbarItem { Button { artworkOnly.toggle() } label: { Label("Solo carta", systemImage: artworkOnly ? "sidebar.right" : "arrow.up.left.and.arrow.down.right") } }
                ToolbarItem { ShareLink(item: "\(selected.name) · \(selected.setAbbreviation) \(selected.collectorNumber.full)") }
            }
        }
        .task(id: selected) {
            detail = nil; failure = nil; zoom = 1
            do {
                let result = try await model.detail(for: selected, cardmarket: cardmarket)
                try Task.checkCancellation(); detail = result
            } catch is CancellationError {} catch { if !Task.isCancelled { failure = error.localizedDescription } }
        }
    }

    private var lens: some View {
        VStack(spacing: 20) {
            GeometryReader { geo in
                ScrollView([.horizontal, .vertical]) {
                    MacOpticalCard(card: selected, enabled: foil)
                        .frame(width: max(180, min(geo.size.width - 80, (geo.size.height - 30) * 63 / 88)) * zoom)
                        .padding(22)
                        .frame(minWidth: geo.size.width, minHeight: geo.size.height)
                }
                .scrollDisabled(zoom == 1)
            }
            Text("Muovi il puntatore sulla carta per inclinare la luce").font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Button { zoom = max(1, zoom - 0.25) } label: { Image(systemName: "minus") }.disabled(zoom == 1)
                Text("\(Int(zoom * 100))%").monospacedDigit()
                Button { zoom = min(3, zoom + 0.25) } label: { Image(systemName: "plus") }.disabled(zoom >= 3)
                Divider().frame(height: 20)
                Toggle("Foil", isOn: $foil).toggleStyle(.switch).controlSize(.small)
                Button { artworkOnly.toggle() } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }.help("Solo carta")
            }.padding(10).modifier(MacGlassControls())
            HStack {
                Button { if let previous { onSelect(previous) } } label: { Label("Precedente", systemImage: "chevron.left") }
                    .disabled(previous == nil).keyboardShortcut(.leftArrow, modifiers: [])
                Spacer()
                Text(position).monospacedDigit().foregroundStyle(.secondary)
                Spacer()
                Button { if let next { onSelect(next) } } label: { Label("Successiva", systemImage: "chevron.right") }
                    .disabled(next == nil).keyboardShortcut(.rightArrow, modifiers: [])
            }.padding(.horizontal, 12)
        }
        .padding(20)
        .background {
            MacCardArtwork(images: selected.images, maximumDimension: 120).blur(radius: 65).opacity(0.20)
                .overlay(.regularMaterial.opacity(0.25)).clipped().allowsHitTesting(false)
        }
    }
}

struct MacCopyCounter: View {
    let model: MacWorkspaceModel
    let card: CardSummary
    var body: some View {
        HStack(spacing: 10) {
            Button { Task { await model.adjust(card, delta: -1) } } label: { Image(systemName: "minus") }
                .disabled(model.copies(card) == 0 || model.writing)
            Text(model.copies(card).formatted()).font(.headline.monospacedDigit())
            Button { Task { await model.adjust(card, delta: 1) } } label: { Image(systemName: "plus") }
                .disabled(model.writing)
        }.padding(8).modifier(MacGlassControls()).accessibilityLabel("Copie possedute")
    }
}

struct MacDetailPanels: View {
    let model: MacWorkspaceModel
    let detail: MacWorkspaceModel.Detail
    let tab: MacDetailTab
    let onSelect: (CardSummary) -> Void
    var wide = false
    @AppStorage("mac.cardmarketEnabled") private var cardmarketEnabled = true
    @State private var refreshedRows: [CardMarketPrintingProjection.Row]?
    @State private var refreshing = false
    @State private var priceError: String?
    private var card: PokemonCard { detail.card }
    private var summary: CardSummary { CardSummary(card: card) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            switch tab {
            case .overview:
                if wide {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), alignment: .top)], alignment: .leading, spacing: 14) {
                        panel("Identità della stampa") { identity }
                        panel("Gioco") { game }
                        panel("Collezione") { collection }
                        panel("Mercato") { market }
                    }
                } else { panel("Identità della stampa") { identity } }
                printings
            case .game: panel("Gioco") { game }
            case .collection:
                panel("Identità della stampa") { identity }
                panel("Collezione") { collection }
                variants
            case .market: panel("Mercato") { market }
            case .printings: printings
            }
        }
    }

    private func panel<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(14)
        .modifier(MacStudioPanel())
    }

    private var identity: some View {
        VStack(alignment: .leading, spacing: 9) {
            LabeledContent("Espansione", value: card.setAbbreviation)
            LabeledContent("Numero", value: card.collectorNumber.full)
            if let rarity = card.rarity {
                LabeledContent("Rarità") {
                    HStack {
                        if let symbol = CardPrintingPresentation.raritySymbol(for: card) { CardRarityMark(symbol: symbol) }
                        Text(CardPrintingPresentation.rarityLabel(for: card) ?? rarity.designation)
                    }
                }
            }
            if let foil = card.foil { LabeledContent("Finitura", value: CardPrintingPresentation.finishLabel(for: card) ?? foil.type) }
            LabeledContent("Lingua", value: card.language.localizedName)
            if let illustrator = card.illustrator { LabeledContent("Artista", value: illustrator) }
            if let mark = card.regulationMark { LabeledContent("Regolamento", value: mark) }
            if let actual = card.images.artworkLanguage, actual != card.language {
                LabeledContent("Immagine", value: actual.localizedName)
            }
        }.font(.subheadline)
    }

    private var game: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let pokemon = card.pokemonDetails {
                HStack {
                    if let hp = pokemon.hp { Text("PS \(hp)").font(.title2.bold()) }
                    Spacer()
                    MacEnergySymbols(types: pokemon.types)
                }
                if let stage = pokemon.stageText ?? pokemon.stage { Text(stage).foregroundStyle(.secondary) }
                if let evolves = pokemon.evolvesFrom { Text("Si evolve da \(evolves)").foregroundStyle(.secondary) }
                if let weakness = pokemon.weakness {
                    LabeledContent("Debolezza") {
                        HStack { MacEnergySymbols(types: weakness.types); Text([weakness.operatorSymbol, weakness.amount.map(String.init)].compactMap { $0 }.joined()) }
                    }
                }
                if let resistances = pokemon.resistances {
                    ForEach(Array(resistances.enumerated()), id: \.offset) { _, resistance in
                        LabeledContent("Resistenza") {
                            HStack { MacEnergySymbols(types: resistance.types); Text([resistance.operatorSymbol, resistance.amount.map(String.init)].compactMap { $0 }.joined()) }
                        }
                    }
                }
                if let retreat = pokemon.retreatCost { LabeledContent("Ritiro") { MacEnergySymbols(types: Array(repeating: .colorless, count: max(0, min(8, retreat)))) } }
                if !pokemon.dexIDs.isEmpty { LabeledContent("Pokédex", value: pokemon.dexIDs.map { "#\($0)" }.joined(separator: ", ")) }
            }
            if let trainer = card.trainerDetails { LabeledContent("Allenatore", value: trainer.rawSubtype ?? trainer.subtype.rawValue) }
            if let energy = card.energyDetails { LabeledContent("Energia", value: String(describing: energy.kind)) }
            ForEach(Array(card.rules.enumerated()), id: \.offset) { _, rule in
                Divider()
                switch rule {
                case let .attack(attack):
                    HStack {
                        MacEnergySymbols(types: attack.cost)
                        Text(attack.name).font(.headline)
                        Spacer()
                        if let damage = attack.damage { Text(damage.rawValue ?? damage.amount.map(String.init) ?? "").font(.headline) }
                    }
                    if let text = attack.text { Text(text).font(.subheadline).foregroundStyle(.secondary) }
                case let .ability(ability):
                    Text("Abilità · \(ability.name)").font(.headline).foregroundStyle(.red)
                    if let text = ability.text { Text(text).font(.subheadline) }
                case let .textBox(box), let .reminder(box), let .unknown(box):
                    if let name = box.name { Text(name).font(.headline) }
                    if let text = box.text { Text(text).font(.subheadline) }
                }
            }
        }
    }

    private var collection: some View {
        VStack(alignment: .leading, spacing: 8) {
            LabeledContent("Copie della variante") { MacCopyCounter(model: model, card: summary) }
            if let owned = model.ownership[card.id] {
                ForEach(owned.copiesByLanguage.keys.sorted(), id: \.self) { language in
                    LabeledContent(CardLanguage(identifier: language).localizedName, value: (owned.copiesByLanguage[language] ?? 0).formatted())
                }
            }
            Text(model.cloudSyncEnabled ? model.cloudSyncStatusText : "Archivio locale del Mac.").font(.caption).foregroundStyle(.secondary)
        }
    }

    private var market: some View {
        VStack(alignment: .leading, spacing: 10) {
            let rows = refreshedRows ?? detail.priceRows
            if rows.isEmpty {
                Text("Nessuna quotazione verificata in cache.").font(.subheadline).foregroundStyle(.secondary)
            } else {
                ForEach(rows) { row in
                    LabeledContent {
                        if let price = row.entry.low ?? row.entry.trend ?? row.entry.marketPrice {
                            Text(price, format: .currency(code: row.entry.currencyCode)).monospacedDigit()
                        } else { Text("—") }
                    } label: {
                        VStack(alignment: .leading) {
                            Text(row.entry.market == .cardmarket ? "Cardmarket" : "TCGplayer").font(.subheadline.bold())
                            Text(CardPrintingPresentation.finishLabel(for: row.card) ?? row.card.foil?.type ?? row.card.id).font(.caption)
                        }
                    }
                }
            }
            if let priceError { Text(priceError).font(.caption).foregroundStyle(.secondary) }
            if card.sourceMetadata.provider == .tcgDex {
                Button("Aggiorna quotazioni", systemImage: "arrow.clockwise") {
                    Task {
                        refreshing = true; defer { refreshing = false }
                        do {
                            try await model.refreshPrice(for: summary)
                            refreshedRows = try await model.detail(for: summary, cardmarket: cardmarketEnabled)?.priceRows
                            priceError = nil
                        } catch { priceError = error.localizedDescription }
                    }
                }.disabled(refreshing)
            }
            Text("Solo prezzi associati alla stampa reale; nessun dato stimato.").font(.caption).foregroundStyle(.secondary)
        }
    }

    private var printings: some View {
        VStack(alignment: .leading, spacing: 14) {
            variants
            panel("Ristampe equivalenti") {
                if detail.reprints.isEmpty { Text("Nessuna altra ristampa verificata.").foregroundStyle(.secondary) }
                else { printingRail(detail.reprints, variants: false) }
            }
        }
    }
    private var variants: some View {
        panel("Finiture e varianti") { printingRail(detail.variants, variants: true) }
    }
    private func printingRail(_ cards: [PokemonCard], variants: Bool) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 12) {
                ForEach(cards) { printing in
                    let item = CardSummary(card: printing)
                    Button { onSelect(item) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            MacCardThumbnail(card: item, maximumDimension: 250).frame(width: 84)
                            Text(variants ? (CardPrintingPresentation.finishLabel(for: printing) ?? printing.foil?.type ?? "—")
                                 : CardPrintingPresentation.identifier(for: printing, short: true))
                                .font(.caption.weight(.medium)).lineLimit(2)
                            Text("\(model.copies(item)) copie").font(.caption2).foregroundStyle(.secondary)
                        }.frame(width: 92, alignment: .leading).padding(6)
                            .background(printing.id == card.id ? Color.accentColor.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 8))
                    }.buttonStyle(.plain)
                }
            }
        }
    }
}
