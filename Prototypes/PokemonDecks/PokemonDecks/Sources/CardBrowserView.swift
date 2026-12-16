import SwiftUI

struct CardBrowserView: View {
    @Environment(TCGDexClient.self) private var client
    @State private var query = ""
    @State private var filters = CardSearchFilters()
    @State private var cards: [PokemonCardSummary] = []
    @State private var sets: [PokemonSetBrief] = []
    @State private var setsByID: [String: PokemonSetBrief] = [:]
    @State private var state: LoadState = .idle
    @State private var selectedCardID: String?
    @State private var gridMode: CardGridMode = .twoColumns
    @State private var expandedSetIDs: Set<String> = []
    @State private var loadingSetIDs: Set<String> = []
    @State private var setCardCache: [String: [PokemonCardSummary]] = [:]

    private var setGroups: [CardSetGroup] {
        if isSetBrowserMode {
            return visibleSets.map { set in
                CardSetGroup(id: set.id, set: set, cards: locallyFiltered(setCardCache[set.id] ?? []))
            }
        }

        var groups: [CardSetGroup] = []
        var indexes: [String: Int] = [:]

        for card in filteredCards {
            let setID = card.setID
            if let index = indexes[setID] {
                groups[index].cards.append(card)
            } else {
                indexes[setID] = groups.count
                groups.append(CardSetGroup(id: setID, set: setsByID[setID], cards: [card]))
            }
        }

        return groups
    }

    private var isSetBrowserMode: Bool {
        query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        filters.type.isEmpty &&
        filters.category.isEmpty &&
        !filters.standardOnly
    }

    private var visibleSets: [PokemonSetBrief] {
        let source: [PokemonSetBrief]
        if let selectedSetID = filters.selectedSetID {
            source = sets.filter { $0.id == selectedSetID }
        } else {
            source = sets
        }

        let number = filters.number.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !number.isEmpty else { return source }

        return source.filter { set in
            guard let cards = setCardCache[set.id] else { return true }
            return locallyFiltered(cards).isEmpty == false
        }
    }

    private var filteredCards: [PokemonCardSummary] {
        cards.filter { card in
            guard filters.selectedSetID == nil || card.setID == filters.selectedSetID else { return false }

            let number = filters.number.trimmingCharacters(in: .whitespacesAndNewlines)
            if !number.isEmpty {
                let localID = card.localId ?? ""
                return localID.localizedCaseInsensitiveContains(number)
            }

            return true
        }
    }

    private func locallyFiltered(_ cards: [PokemonCardSummary]) -> [PokemonCardSummary] {
        cards.filter { card in
            let number = filters.number.trimmingCharacters(in: .whitespacesAndNewlines)
            if !number.isEmpty {
                let localID = card.localId ?? ""
                return localID.localizedCaseInsensitiveContains(number)
            }
            return true
        }
    }

    private var filterKey: String {
        [
            query,
            filters.selectedSetID ?? "",
            filters.number,
            filters.type,
            filters.category,
            filters.standardOnly ? "standard" : ""
        ].joined(separator: "|")
    }

    var body: some View {
        Group {
            if cards.isEmpty && (state == .idle || state == .loading) {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(ClayPageBackground())
            } else if case .failed(let message) = state {
                ContentUnavailableView("Ricerca non riuscita", systemImage: "wifi.exclamationmark", description: Text(message))
                    .background(ClayPageBackground())
            } else {
                cardSections
            }
        }
        .navigationTitle("Carte")
        .toolbarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Cerca per nome")
        .task {
            await loadCards()
        }
        .task(id: filterKey) {
            try? await Task.sleep(for: .milliseconds(320))
            guard !Task.isCancelled else { return }
            await loadCards()
        }
        .sheet(item: $selectedCardID) { cardID in
            CardDetailSheet(cardID: cardID)
        }
        .navigationDestination(for: PokemonSetBrief.self) { set in
            SetCardsView(set: set, gridMode: $gridMode)
        }
    }

    private var cardSections: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SearchHero(resultCount: isSetBrowserMode ? loadedCardCount : filteredCards.count, setCount: setGroups.count)

                CardFilterPanel(filters: $filters, gridMode: $gridMode, sets: sets)
                    .padding(.horizontal)

                if isSetBrowserMode {
                    SetCatalogGrid(sets: visibleSets)
                        .padding(.horizontal)
                } else if filteredCards.isEmpty {
                    ContentUnavailableView("Nessuna carta", systemImage: "rectangle.stack.badge.minus", description: Text("Prova a togliere qualche filtro."))
                        .frame(maxWidth: .infinity)
                        .padding(.top, 28)
                } else {
                    LazyVStack(spacing: 26, pinnedViews: [.sectionHeaders]) {
                        ForEach(setGroups) { group in
                            Section {
                                if isSetBrowserMode && !expandedSetIDs.contains(group.id) {
                                    SetCollapsedHint(set: group.set)
                                        .padding(.horizontal)
                                } else if loadingSetIDs.contains(group.id) {
                                    ProgressView()
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 24)
                                } else if group.cards.isEmpty {
                                    ContentUnavailableView("Nessuna carta", systemImage: "rectangle.stack.badge.minus")
                                        .padding(.horizontal)
                                } else {
                                    CardGrid(cards: group.cards, setTitle: group.title, gridMode: gridMode) { cardID in
                                        selectedCardID = cardID
                                    }
                                    .padding(.horizontal)
                                }
                            } header: {
                                CardSetHeader(
                                    group: group,
                                    isExpanded: expandedSetIDs.contains(group.id),
                                    isLoading: loadingSetIDs.contains(group.id),
                                    isInteractive: isSetBrowserMode
                                ) {
                                    Task { await toggleSet(group.id) }
                                }
                                    .padding(.horizontal)
                                    .padding(.top, 4)
                            }
                        }
                    }
                }
            }
            .padding(.vertical)
        }
        .background(ClayPageBackground())
        .overlay(alignment: .bottom) {
            if case .loading = state, !cards.isEmpty {
                ProgressView()
                    .padding(12)
                    .clayGlass(cornerRadius: 18)
                    .padding(.bottom, 10)
            }
        }
    }

    private var loadedCardCount: Int {
        setGroups.reduce(0) { $0 + $1.cards.count }
    }

    private func loadCards() async {
        state = .loading
        do {
            let loadedSets = try await client.sets()
            sets = loadedSets.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            setsByID = Dictionary(uniqueKeysWithValues: loadedSets.map { ($0.id, $0) })

            if isSetBrowserMode {
                cards = []
                state = .loaded
                if let selectedSetID = filters.selectedSetID {
                    expandedSetIDs.insert(selectedSetID)
                    await loadSetIfNeeded(selectedSetID)
                }
                return
            }

            let loadedCards: [PokemonCardSummary]
            loadedCards = try await client.cards(
                query: query,
                pageSize: 250,
                localId: filters.number,
                type: filters.type,
                category: filters.category,
                standardOnly: filters.standardOnly
            )

            cards = loadedCards
            state = .loaded
        } catch is CancellationError {
            return
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    private func toggleSet(_ setID: String) async {
        if expandedSetIDs.contains(setID) {
            expandedSetIDs.remove(setID)
        } else {
            expandedSetIDs.insert(setID)
            await loadSetIfNeeded(setID)
        }
    }

    private func loadSetIfNeeded(_ setID: String) async {
        guard setCardCache[setID] == nil, !loadingSetIDs.contains(setID) else { return }
        loadingSetIDs.insert(setID)
        defer { loadingSetIDs.remove(setID) }

        do {
            let detail = try await client.setCards(id: setID)
            setCardCache[setID] = detail.cards
        } catch {
            setCardCache[setID] = []
        }
    }
}

struct CardSearchFilters: Equatable {
    var selectedSetID: String?
    var number = ""
    var type = ""
    var category = ""
    var standardOnly = false

    mutating func reset() {
        selectedSetID = nil
        number = ""
        type = ""
        category = ""
        standardOnly = false
    }

    var hasActiveFilters: Bool {
        selectedSetID != nil || !number.isEmpty || !type.isEmpty || !category.isEmpty || standardOnly
    }
}

enum CardGridMode: Int, CaseIterable, Identifiable {
    case twoColumns = 2
    case threeColumns = 3

    var id: Int { rawValue }

    var title: String {
        "\(rawValue)"
    }
}

struct CardSetGroup: Identifiable {
    let id: String
    let set: PokemonSetBrief?
    var cards: [PokemonCardSummary]

    var title: String {
        self.set?.name ?? id.uppercased()
    }

    var subtitle: String {
        if let official = self.set?.cardCount?.official {
            return "\(id.uppercased()) · \(official) carte ufficiali"
        }
        return id.uppercased()
    }

    var symbolURL: URL? {
        guard let symbol = self.set?.symbol else { return nil }
        return URL(string: symbol + ".webp")
    }
}

struct SearchHero: View {
    let resultCount: Int
    let setCount: Int

    var body: some View {
        GlassPanel(cornerRadius: 34) {
            HStack(alignment: .bottom, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Catalogo TCGdex")
                        .font(.largeTitle.weight(.black))
                        .foregroundStyle(ClayTheme.ink)
                    Text("Carte ordinate per espansione, con filtri per restringere la ricerca.")
                        .font(.subheadline)
                        .foregroundStyle(ClayTheme.muted)
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 4) {
                    Text("\(resultCount)")
                        .font(.title.weight(.black).monospacedDigit())
                        .foregroundStyle(ClayTheme.blush)
                    Text("\(setCount) set")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(ClayTheme.muted)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(.white.opacity(0.36), in: Capsule())
            }
        }
        .padding(.horizontal)
    }
}

struct SetCatalogGrid: View {
    let sets: [PokemonSetBrief]

    private var columns: [GridItem] {
        [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: 14) {
            ForEach(sets) { set in
                NavigationLink(value: set) {
                    SetCatalogCell(set: set)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct SetCatalogCell: View {
    let set: PokemonSetBrief

    private var logoURL: URL? {
        guard let logo = set.logo else { return nil }
        return URL(string: logo + ".webp")
    }

    private var symbolURL: URL? {
        guard let symbol = set.symbol else { return nil }
        return URL(string: symbol + ".webp")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                ClayTheme.surface.opacity(0.80),
                                ClayTheme.sky.opacity(0.13),
                                ClayTheme.blush.opacity(0.10)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(height: 112)

                AsyncImage(url: logoURL) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFit()
                            .padding(18)
                    default:
                        Image(systemName: "sparkles.rectangle.stack.fill")
                            .font(.largeTitle.weight(.bold))
                            .foregroundStyle(ClayTheme.lilac)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                AsyncImage(url: symbolURL) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFit()
                    default:
                        Image(systemName: "seal.fill")
                            .font(.caption.weight(.black))
                            .foregroundStyle(ClayTheme.sky)
                    }
                }
                .frame(width: 28, height: 28)
                .padding(8)
                .background(.white.opacity(0.72), in: Circle())
                .padding(10)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(set.name)
                    .font(.subheadline.weight(.black))
                    .foregroundStyle(ClayTheme.ink)
                    .lineLimit(2)
                    .frame(minHeight: 38, alignment: .topLeading)

                HStack(spacing: 6) {
                    Label("\(set.cardCount?.official ?? set.cardCount?.total ?? 0)", systemImage: "rectangle.stack.fill")
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right.circle.fill")
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(ClayTheme.muted)
            }
        }
        .padding(10)
        .clayGlass(tint: ClayTheme.paper.opacity(0.34), cornerRadius: 26, interactive: true)
    }
}

struct SetCardsView: View {
    @Environment(TCGDexClient.self) private var client
    let set: PokemonSetBrief
    @Binding var gridMode: CardGridMode
    @State private var cards: [PokemonCardSummary] = []
    @State private var state: LoadState = .idle
    @State private var selectedCardID: String?
    @State private var inSetQuery = ""

    private var filteredCards: [PokemonCardSummary] {
        let query = inSetQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return cards }

        return cards.filter { card in
            card.name.localizedCaseInsensitiveContains(query) ||
            (card.localId?.localizedCaseInsensitiveContains(query) == true)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SetDetailHero(set: set, loadedCount: cards.count, gridMode: $gridMode)
                    .padding(.horizontal)

                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(ClayTheme.lilac)
                    TextField("Cerca nel set o numero carta", text: $inSetQuery)
                        .textInputAutocapitalization(.never)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(.white.opacity(0.42), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .padding(.horizontal)

                content
            }
            .padding(.vertical)
        }
        .background(ClayPageBackground())
        .navigationTitle(set.name)
        .toolbarTitleDisplayMode(.inline)
        .task {
            await loadCards()
        }
        .sheet(item: $selectedCardID) { cardID in
            CardDetailSheet(cardID: cardID)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch state {
        case .idle, .loading:
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.top, 34)
        case .failed(let message):
            ContentUnavailableView("Set non caricato", systemImage: "wifi.exclamationmark", description: Text(message))
                .frame(maxWidth: .infinity)
                .padding(.horizontal)
        case .loaded:
            if filteredCards.isEmpty {
                ContentUnavailableView("Nessuna carta", systemImage: "rectangle.stack.badge.minus", description: Text("Prova con un altro nome o numero."))
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal)
            } else {
                CardGrid(cards: filteredCards, setTitle: set.name, gridMode: gridMode) { cardID in
                    selectedCardID = cardID
                }
                .padding(.horizontal)
            }
        }
    }

    private func loadCards() async {
        guard cards.isEmpty else { return }
        state = .loading
        do {
            let detail = try await client.setCards(id: set.id)
            cards = detail.cards
            state = .loaded
        } catch {
            state = .failed(error.localizedDescription)
        }
    }
}

struct SetDetailHero: View {
    let set: PokemonSetBrief
    let loadedCount: Int
    @Binding var gridMode: CardGridMode

    private var logoURL: URL? {
        guard let logo = set.logo else { return nil }
        return URL(string: logo + ".webp")
    }

    var body: some View {
        GlassPanel(cornerRadius: 34) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 14) {
                    AsyncImage(url: logoURL) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .scaledToFit()
                        default:
                            Image(systemName: "rectangle.stack.fill")
                                .font(.largeTitle.weight(.bold))
                                .foregroundStyle(ClayTheme.lilac)
                        }
                    }
                    .frame(width: 112, height: 70)
                    .padding(12)
                    .background(.white.opacity(0.42), in: RoundedRectangle(cornerRadius: 22, style: .continuous))

                    VStack(alignment: .leading, spacing: 6) {
                        Text(set.name)
                            .font(.title2.weight(.black))
                            .foregroundStyle(ClayTheme.ink)
                            .lineLimit(2)
                        Text("\(loadedCount)/\(set.cardCount?.official ?? set.cardCount?.total ?? loadedCount) carte caricate")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(ClayTheme.muted)
                    }

                    Spacer(minLength: 0)
                }

                HStack {
                    Label(set.id.uppercased(), systemImage: "seal.fill")
                        .font(.caption.weight(.black))
                        .foregroundStyle(ClayTheme.sky)

                    Spacer()

                    GridModePicker(gridMode: $gridMode)
                }
            }
        }
    }
}

struct CardFilterPanel: View {
    @Binding var filters: CardSearchFilters
    @Binding var gridMode: CardGridMode
    let sets: [PokemonSetBrief]

    private let types = ["Erba", "Fuoco", "Acqua", "Lampo", "Psico", "Lotta", "Oscurita", "Metallo", "Drago", "Incolore"]
    private let categories = ["Pokémon", "Allenatore", "Energia"]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Filtri", systemImage: "line.3.horizontal.decrease.circle.fill")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(ClayTheme.ink)

                Spacer()

                GridModePicker(gridMode: $gridMode)

                Button {
                    filters.reset()
                } label: {
                    Label("Reset", systemImage: "arrow.counterclockwise")
                        .labelStyle(.iconOnly)
                }
                .disabled(!filters.hasActiveFilters)
                .foregroundStyle(filters.hasActiveFilters ? ClayTheme.blush : ClayTheme.muted.opacity(0.45))
            }

            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    Menu {
                        Button("Tutti i set") { filters.selectedSetID = nil }
                        Divider()
                        ForEach(sets) { set in
                            Button(set.name) { filters.selectedSetID = set.id }
                        }
                    } label: {
                        FilterChip(title: selectedSetTitle, symbol: "rectangle.stack.fill", isActive: filters.selectedSetID != nil)
                    }

                    Menu {
                        Button("Tutti i tipi") { filters.type = "" }
                        Divider()
                        ForEach(types, id: \.self) { type in
                            Button(type) { filters.type = type }
                        }
                    } label: {
                        FilterChip(title: filters.type.isEmpty ? "Tipo" : filters.type, symbol: "circle.hexagongrid.fill", isActive: !filters.type.isEmpty)
                    }

                    Menu {
                        Button("Tutte le categorie") { filters.category = "" }
                        Divider()
                        ForEach(categories, id: \.self) { category in
                            Button(category) { filters.category = category }
                        }
                    } label: {
                        FilterChip(title: filters.category.isEmpty ? "Categoria" : filters.category, symbol: "tag.fill", isActive: !filters.category.isEmpty)
                    }

                    Button {
                        filters.standardOnly.toggle()
                    } label: {
                        FilterChip(title: "Standard", symbol: "checkmark.seal.fill", isActive: filters.standardOnly)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)

            HStack(spacing: 10) {
                Image(systemName: "number")
                    .foregroundStyle(ClayTheme.lilac)
                TextField("Numero carta", text: $filters.number)
                    .keyboardType(.numbersAndPunctuation)
                    .textInputAutocapitalization(.never)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(.white.opacity(0.42), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .padding(16)
        .clayGlass(tint: ClayTheme.paper.opacity(0.32), cornerRadius: 28)
    }

    private var selectedSetTitle: String {
        guard let selectedSetID = filters.selectedSetID else { return "Tutti i set" }
        return sets.first(where: { $0.id == selectedSetID })?.name ?? selectedSetID.uppercased()
    }
}

struct GridModePicker: View {
    @Binding var gridMode: CardGridMode

    var body: some View {
        HStack(spacing: 4) {
            ForEach(CardGridMode.allCases) { mode in
                Button {
                    withAnimation(.snappy(duration: 0.18)) {
                        gridMode = mode
                    }
                } label: {
                    Label("\(mode.rawValue) colonne", systemImage: mode == .twoColumns ? "square.grid.2x2.fill" : "square.grid.3x3.fill")
                        .labelStyle(.iconOnly)
                        .font(.caption.weight(.bold))
                        .frame(width: 34, height: 30)
                        .foregroundStyle(gridMode == mode ? .white : ClayTheme.ink)
                        .background(gridMode == mode ? ClayTheme.lilac : .white.opacity(0.42), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(mode.rawValue) colonne")
            }
        }
        .padding(3)
        .background(.white.opacity(0.32), in: Capsule())
    }
}

struct FilterChip: View {
    let title: String
    let symbol: String
    let isActive: Bool

    var body: some View {
        Label(title, systemImage: symbol)
            .font(.caption.weight(.bold))
            .lineLimit(1)
            .foregroundStyle(isActive ? .white : ClayTheme.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(isActive ? ClayTheme.blush : .white.opacity(0.46), in: Capsule())
    }
}

struct CardSetHeader: View {
    let group: CardSetGroup
    let isExpanded: Bool
    let isLoading: Bool
    let isInteractive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                AsyncImage(url: group.symbolURL) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFit()
                    default:
                        Image(systemName: "sparkles.rectangle.stack.fill")
                            .font(.title3)
                            .foregroundStyle(ClayTheme.lilac)
                    }
                }
                .frame(width: 34, height: 34)
                .padding(8)
                .background(.white.opacity(0.52), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(group.title)
                        .font(.title3.weight(.black))
                        .foregroundStyle(ClayTheme.ink)
                        .lineLimit(1)
                    Text(group.subtitle)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(ClayTheme.muted)
                }

                Spacer()

                if isLoading {
                    ProgressView()
                } else {
                    Text(headerCountText)
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(ClayTheme.ink)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(.white.opacity(0.46), in: Capsule())
                }

                if isInteractive {
                    Image(systemName: isExpanded ? "chevron.up.circle.fill" : "chevron.down.circle.fill")
                        .foregroundStyle(ClayTheme.blush)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isInteractive)
        .padding(12)
        .clayGlass(tint: ClayTheme.paper.opacity(0.40), cornerRadius: 24)
    }

    private var headerCountText: String {
        if isInteractive && !isExpanded {
            return "\(group.set?.cardCount?.official ?? group.cards.count)"
        }
        return "\(group.cards.count)"
    }
}

struct SetCollapsedHint: View {
    let set: PokemonSetBrief?

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "hand.tap.fill")
                .foregroundStyle(ClayTheme.blush)
            Text("Apri il set per caricare tutte le carte\(set?.cardCount?.official.map { " (\($0))" } ?? "").")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(ClayTheme.muted)
            Spacer()
        }
        .padding(14)
        .background(.white.opacity(0.32), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct CardGrid: View {
    let cards: [PokemonCardSummary]
    let setTitle: String
    let gridMode: CardGridMode
    let onSelect: (String) -> Void

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 12), count: gridMode.rawValue)
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(cards) { card in
                Button {
                    onSelect(card.id)
                } label: {
                    CardResultTile(card: card, setTitle: setTitle, gridMode: gridMode)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

enum LoadState: Equatable {
    case idle
    case loading
    case loaded
    case failed(String)
}

struct CardResultTile: View {
    let card: PokemonCardSummary
    let setTitle: String
    let gridMode: CardGridMode

    private var artHeight: CGFloat {
        gridMode == .twoColumns ? 188 : 142
    }

    private var imageSize: CGSize {
        gridMode == .twoColumns ? CGSize(width: 112, height: 156) : CGSize(width: 82, height: 116)
    }

    private var tilePadding: CGFloat {
        gridMode == .twoColumns ? 11 : 8
    }

    var body: some View {
        VStack(alignment: .leading, spacing: gridMode == .twoColumns ? 10 : 7) {
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                ClayTheme.sky.opacity(0.22),
                                ClayTheme.blush.opacity(0.18),
                                ClayTheme.apricot.opacity(0.16)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(height: artHeight)

                CardThumb(url: card.image.map { URL(string: $0 + "/high.webp") } ?? nil)
                    .frame(width: imageSize.width, height: imageSize.height)
                    .rotationEffect(.degrees(-2))
                    .shadow(color: ClayTheme.ink.opacity(0.18), radius: gridMode == .twoColumns ? 14 : 10, x: 0, y: 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)

                Text(card.localId ?? card.id)
                    .font((gridMode == .twoColumns ? Font.caption2 : Font.system(size: 9)).weight(.black).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, gridMode == .twoColumns ? 9 : 7)
                    .padding(.vertical, gridMode == .twoColumns ? 6 : 5)
                    .background(ClayTheme.ink.opacity(0.68), in: Capsule())
                    .padding(gridMode == .twoColumns ? 10 : 7)
            }

            VStack(alignment: .leading, spacing: gridMode == .twoColumns ? 5 : 3) {
                Text(card.name)
                    .font((gridMode == .twoColumns ? Font.subheadline : Font.caption).weight(.black))
                    .foregroundStyle(ClayTheme.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(minHeight: gridMode == .twoColumns ? 38 : 30, alignment: .topLeading)

                if gridMode == .twoColumns {
                    Text(setTitle)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(ClayTheme.muted)
                        .lineLimit(1)
                }
            }
        }
        .padding(tilePadding)
        .clayGlass(tint: ClayTheme.paper.opacity(0.34), cornerRadius: gridMode == .twoColumns ? 26 : 22, interactive: true)
    }
}

struct CardThumb: View {
    let url: URL?

    var body: some View {
        AsyncImage(url: url) { phase in
            switch phase {
            case .empty:
                UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 10, bottomTrailingRadius: 20, topTrailingRadius: 12, style: .continuous)
                    .fill(.thinMaterial)
                    .overlay { ProgressView() }
            case .success(let image):
                image
                    .resizable()
                    .scaledToFit()
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 10, bottomTrailingRadius: 20, topTrailingRadius: 12, style: .continuous))
            case .failure:
                UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 10, bottomTrailingRadius: 20, topTrailingRadius: 12, style: .continuous)
                    .fill(.thinMaterial)
                    .overlay {
                        Image(systemName: "photo")
                            .foregroundStyle(.secondary)
                    }
            @unknown default:
                EmptyView()
            }
        }
    }
}
