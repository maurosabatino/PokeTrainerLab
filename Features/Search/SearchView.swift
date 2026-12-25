import PokeTrainerLabData
import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

struct SearchView: View {
    @Environment(\.appTheme) private var appTheme
    @State private var hasRequestedSearch: Bool
    @State private var viewModel: SearchViewModel
    @State private var isFiltersPresented = false
    @State private var isScannerPresented = false
    @State private var presentation: ExpansionPresentation
    @State private var binderPage = 0
    @State private var isPresentationSheetPresented = false
    @State private var ownershipBySlotID: [String: CardCollectionSlotOwnershipSummary] = [:]
    private let presentationStore = ExpansionPresentationStore()

    private let cardRepository: CardRepository
    private let cardSetRepository: (any CardSetRepository)?
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let deckRepository: DeckRepository?
    private let personalEventRepository: PersonalEventRepository?
    private let personalEventReminderScheduler: (any EventReminderScheduler)?
    private let userProfileRepository: (any UserProfileRepository)?
    private let offlineDownloads: OfflineDownloadManager?
    private let logger: AppLogger?
    private let onClose: (() -> Void)?

    init(
        cardRepository: CardRepository,
        cardSetRepository: CardSetRepository? = nil,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository? = nil,
        userProfileRepository: (any UserProfileRepository)? = nil,
        banListRepository: (any BanListRepository)? = nil,
        personalEventRepository: PersonalEventRepository? = nil,
        personalEventReminderScheduler: (any EventReminderScheduler)? = nil,
        logger: AppLogger? = nil,
        offlineDownloads: OfflineDownloadManager? = nil,
        onClose: (() -> Void)? = nil,
        illustrator: String? = nil
    ) {
        // Scoped navigation is active before the first render. Starting it
        // from onChange(initial:) would restart/cancel its initial load.
        _hasRequestedSearch = State(initialValue: illustrator?.normalizedForSearch.isEmpty == false)
        let saved = presentationStore.load(scope: "search")
        _presentation = State(initialValue: saved)
        let pageKey = "search.\(illustrator?.normalizedForSearch ?? "")"
        _binderPage = State(initialValue: saved.binder.rememberPage ? presentationStore.page(scope: pageKey) : 0)
        _viewModel = State(
            initialValue: SearchViewModel(
                cardRepository: cardRepository,
                cardSetRepository: cardSetRepository,
                userProfileRepository: userProfileRepository,
                banListRepository: banListRepository,
                deckRepository: deckRepository,
                personalEventRepository: personalEventRepository,
                logger: logger,
                illustrator: illustrator
            )
        )
        self.cardRepository = cardRepository
        self.cardSetRepository = cardSetRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.personalEventRepository = personalEventRepository
        self.personalEventReminderScheduler = personalEventReminderScheduler
        self.userProfileRepository = userProfileRepository
        self.offlineDownloads = offlineDownloads
        self.logger = logger
        self.onClose = onClose
    }

    var body: some View {
        if viewModel.illustrator != nil {
            searchContent
        } else {
            NavigationStack { searchContent }
        }
    }

    private var searchContent: some View {
        content
            .navigationTitle(viewModel.illustrator ?? L10n.Common.Tab.search)
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: Bindable(viewModel).searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: viewModel.illustrator == nil ? L10n.Search.prompt : L10n.Search.artistPrompt
            )
            .toolbar {
                if let onClose {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(action: onClose) {
                            Image(systemName: "xmark")
                        }
                        .accessibilityLabel(L10n.Common.cancel)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    filterButton
                }
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                ToolbarItem(placement: .topBarTrailing) {
                    AppOverflowMenu {
                        Picker(L10n.Common.view, selection: $presentation.layout) {
                            ForEach(ExpansionCardLayout.allCases, id: \.self) { mode in
                                Text(ExpansionPresentationText.title(mode)).tag(mode)
                            }
                        }
                        Button {
                            isPresentationSheetPresented = true
                        } label: {
                            Label(String(localized: "expansion.presentation.title"), systemImage: "slider.horizontal.3")
                        }
                        .accessibilityIdentifier("search.presentation.open")
                        if viewModel.illustrator == nil {
                            Button {
                                isScannerPresented = true
                            } label: {
                                Label(L10n.CardScanner.entry, systemImage: "camera.viewfinder")
                            }
                        }
                    }
                }
            }
            .sheet(isPresented: $isScannerPresented) {
                CardScannerView(
                    cardRepository: cardRepository,
                    cardOwnershipRepository: cardOwnershipRepository,
                    deckRepository: deckRepository,
                    preferredLanguage: userProfileRepository?.load().cardLanguage,
                    logger: logger
                )
            }
            .sheet(isPresented: $isPresentationSheetPresented) {
                CardBrowserPresentationSheet(
                    presentation: $presentation,
                    sampleSlots: Array(viewModel.printingResults.prefix(25)),
                    ownedSlotIDs: Set(ownershipBySlotID.values.filter(\.isOwned).map(\.slotID)),
                    isExpansion: false
                )
            }
            .onChange(of: presentation) { _, value in
                presentationStore.save(value, scope: "search")
                presentationStore.savePage(value.binder.rememberPage ? binderPage : 0, scope: binderScope)
            }
            .onChange(of: binderPage) { _, value in
                if presentation.binder.rememberPage { presentationStore.savePage(value, scope: binderScope) }
            }
            .onChange(of: viewModel.searchText) { _, _ in binderPage = 0 }
            .sheet(isPresented: $isFiltersPresented) {
                SearchFilterSheet(
                    activeFiltersCount: viewModel.activeFiltersCount,
                    selectedCardType: viewModel.selectedCardType,
                    selectedTags: viewModel.selectedTags,
                    selectedFormatFilter: viewModel.selectedFormatFilter,
                    onSelectCardType: viewModel.selectCardType,
                    onToggleTag: viewModel.toggleTag,
                    onSelectFormatFilter: viewModel.selectFormatFilter,
                    onResetFilters: viewModel.resetFilters
                )
            }
            .onChange(of: viewModel.isSearchActive, initial: true) { _, isActive in
                if isActive { hasRequestedSearch = true }
            }
            .task(id: hasRequestedSearch) {
                if hasRequestedSearch { await viewModel.load() }
            }
            .task(id: viewModel.criteria) { await viewModel.updateResults() }
            .task(id: visibleOwnershipVariantIDs) { await loadOwnership() }
            .onReceive(NotificationCenter.default.publisher(for: .userDataSyncDidApply).receive(on: DispatchQueue.main)) { _ in
                Task { await loadOwnership() }
            }
    }

    @ViewBuilder
    private var content: some View {
        if let errorMessage = viewModel.errorMessage,
           viewModel.expansionResults.isEmpty, viewModel.globalResults.isEmpty {
            PTLStateView(
                PTLStateContent(kind: .error, title: L10n.Search.loadErrorTitle, message: errorMessage)
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(appTheme.palette.background)
        } else if !viewModel.isSearchActive {
            idleState
        } else if viewModel.printingResults.isEmpty, viewModel.expansionResults.isEmpty,
                  viewModel.globalResults.isEmpty {
            // While the debounce/computation runs, empty means "not yet",
            // not "no match": never flash the no-results state per key.
            Group {
                if viewModel.isLoading || viewModel.isSearching {
                    PTLStateView(PTLStateContent(kind: .loading, title: L10n.Search.loadingCards))
                } else {
                    PTLStateView(
                        PTLStateContent(
                            kind: .noResults,
                            title: L10n.Common.noResultsTitle,
                            message: L10n.Common.noResultsMessage(
                                query: viewModel.searchText.isEmpty ? (viewModel.illustrator ?? "") : viewModel.searchText
                            )
                        )
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(appTheme.palette.background)
        } else {
            resultsList
        }
    }

    private var idleState: some View {
        PTLStateView(
            PTLStateContent(
                kind: .empty,
                title: L10n.Search.idleTitle,
                message: L10n.Search.idleDescription,
                systemImage: "magnifyingglass"
            )
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(appTheme.palette.background)
    }

    private var resultsList: some View {
        VStack(spacing: PTLSpacing.sm) {
            if !viewModel.globalResults.isEmpty {
                globalResultsList
            }
            if !viewModel.expansionResults.isEmpty {
                expansionResultsList
            }
            if viewModel.printingResults.isEmpty, viewModel.isLoading {
                PTLInlineLoadingText(text: L10n.Search.loadingCards)
                    .padding(PTLSpacing.md)
            } else if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(appTheme.palette.textSecondary)
                    .padding(PTLSpacing.md)
            } else {
                cardResults
            }
        }
    }

    /// Decks / Pokédex / personal tournaments matching the same query.
    private var globalResultsList: some View {
        List {
            if !viewModel.globalResults.decks.isEmpty {
                Section(L10n.Search.decksTitle) {
                    ForEach(viewModel.globalResults.decks) { deck in
                        NavigationLink {
                            DeckDetailView(
                                deck: deck, cardRepository: cardRepository,
                                cardOwnershipRepository: cardOwnershipRepository,
                                deckRepository: deckRepository, logger: logger
                            )
                        } label: {
                            Label(deck.name, systemImage: "square.stack.3d.up")
                        }
                    }
                }
            }
            if !viewModel.globalResults.species.isEmpty {
                Section(L10n.Search.pokedexTitle) {
                    ForEach(viewModel.globalResults.species) { species in
                        NavigationLink {
                            PokedexSpeciesDetailView(
                                species: species, cardRepository: cardRepository,
                                cardOwnershipRepository: cardOwnershipRepository,
                                deckRepository: deckRepository, logger: logger
                            )
                        } label: {
                            Label(
                                species.displayName, systemImage: "book.closed"
                            )
                        }
                    }
                }
            }
            if !viewModel.globalResults.events.isEmpty, let personalEventRepository {
                Section(L10n.Search.eventsTitle) {
                    ForEach(viewModel.globalResults.events) { event in
                        NavigationLink {
                            PersonalCalendarView(
                                repository: personalEventRepository,
                                reminderScheduler: personalEventReminderScheduler,
                                deckRepository: deckRepository, logger: logger
                            )
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(event.title)
                                Text(event.startsAt, format: .dateTime.day().month().year())
                                    .font(.caption)
                                    .foregroundStyle(appTheme.palette.textSecondary)
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .frame(maxHeight: 320)
    }

    private var expansionResultsList: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: PTLSpacing.sm) {
                Text(L10n.Search.expansionsTitle)
                    .font(.headline)
                if viewModel.isExpansionResultsTruncated {
                    Text(L10n.Search.resultsTruncated(
                        shown: viewModel.expansionResults.count,
                        total: viewModel.totalExpansionResults
                    ))
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
                }
            }
            .padding(.horizontal, PTLSpacing.screen)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: PTLSpacing.sm) {
                    ForEach(viewModel.expansionResults) { set in
                        NavigationLink {
                            ExpansionFamilyView(
                                set: set,
                                cardSetRepository: cardSetRepository,
                                cardRepository: cardRepository,
                                cardOwnershipRepository: cardOwnershipRepository,
                                deckRepository: deckRepository,
                                logger: logger,
                                offlineDownloads: offlineDownloads
                            )
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(set.name).font(.subheadline.weight(.semibold))
                                Text(verbatim: set.abbreviation)
                                    .font(.caption)
                                    .foregroundStyle(appTheme.palette.textSecondary)
                            }
                            .padding(PTLSpacing.sm)
                            .background(
                                appTheme.palette.surface,
                                in: RoundedRectangle(cornerRadius: 14)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, PTLSpacing.screen)
            }
        }
        .padding(.vertical, PTLSpacing.sm)
        .background(appTheme.palette.background)
    }

    /// One shared rendering surface for free search, illustrator search,
    /// the Pokédex and owned collection; no overlay tiles or icon-only rows.
    private var cardResults: some View {
        ScrollView {
            CardBrowserContent(
                slots: viewModel.printingResults,
                ownership: ownershipBySlotID,
                presentation: presentation,
                page: $binderPage,
                identifierPrefix: "search.result", destination: { cardDetail($0) }
            )
            .padding(.horizontal, presentation.layout == .grid ? PTLCardGridLayout.screenInset : PTLSpacing.md)
            .padding(.vertical, PTLSpacing.sm)
            if viewModel.illustrator != nil, viewModel.isCardResultsTruncated {
                Button(L10n.Search.showMore) { viewModel.showMoreArtistResults() }
                    .buttonStyle(.glass)
                    .disabled(viewModel.isSearching)
                    .padding(PTLSpacing.md)
                    .accessibilityIdentifier("search.artist.showMore")
            }
        }
        .background(appTheme.palette.background)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .top, spacing: 0) { resultsCountBanner }
    }

    private var binderScope: String { "search.\(viewModel.illustrator?.normalizedForSearch ?? "")" }

    private var visibleOwnershipVariantIDs: Set<String> {
        Set(viewModel.printingResults.flatMap { $0.variants.map(\.id) })
    }

    private func loadOwnership() async {
        let slots = viewModel.printingResults
        let ids = visibleOwnershipVariantIDs
        guard let cardOwnershipRepository, !ids.isEmpty else {
            ownershipBySlotID = [:]
            return
        }
        do {
            let records = try await cardOwnershipRepository.ownerships(for: ids)
            let counts = records.dictionaryByVariantID().mapValues(\.copiesCount)
            try Task.checkCancellation()
            guard ids == visibleOwnershipVariantIDs else { return }
            ownershipBySlotID = Dictionary(uniqueKeysWithValues: slots.map { slot in
                let copies = slot.variants.map { max(0, counts[$0.id] ?? 0) }
                return (slot.id, CardCollectionSlotOwnershipSummary(
                    slotID: slot.id, ownedVariantsCount: copies.filter { $0 > 0 }.count,
                    totalVariantsCount: copies.count, totalOwnedCopiesCount: Int.saturatedSum(copies)
                ))
            })
        } catch is CancellationError {
            return
        } catch {
            logger?.error("Failed loading owned copies for search browser: \(error)")
        }
    }

    private func cardDetail(_ slot: CatalogPrintingSlot) -> some View {
        let card = slot.representative
        return CardDetailView(
            cardID: card.id, cardLanguage: card.language,
            browseCards: viewModel.printingResults.map { CardSummary(card: $0.representative) },
            cardRepository: cardRepository, cardOwnershipRepository: cardOwnershipRepository,
            deckRepository: deckRepository, logger: logger
        )
    }

    private var resultsCountBanner: some View {
        Text(
            viewModel.isCardResultsTruncated
                ? (viewModel.illustrator == nil
                    ? L10n.Search.resultsTruncated(shown: viewModel.printingResults.count, total: viewModel.totalCardResults)
                    : L10n.Search.resultsShowing(shown: viewModel.printingResults.count, total: viewModel.totalCardResults))
                : L10n.Search.resultsCount(viewModel.totalCardResults)
        )
            .font(.caption.weight(.medium))
            .foregroundStyle(appTheme.palette.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, PTLSpacing.xs)
            .background(.regularMaterial)
            .accessibilityIdentifier("search.results.count")
    }

    private var filterButton: some View {
        Button {
            isFiltersPresented = true
        } label: {
            filterButtonIcon
        }
        .accessibilityLabel(
            viewModel.activeFiltersCount > 0
                ? L10n.Search.filtersActiveAccessibility(count: viewModel.activeFiltersCount)
                : L10n.Search.filtersAccessibility
        )
    }

    /// Plain symbol, no custom badge bubble: the glass toolbar button
    /// supplies the circle, the filled variant marks active filters and
    /// the count stays in the accessibility label.
    private var filterButtonIcon: some View {
        Image(
            systemName: viewModel.activeFiltersCount > 0
                ? "line.3.horizontal.decrease.circle.fill"
                : "line.3.horizontal.decrease"
        )
    }
}
