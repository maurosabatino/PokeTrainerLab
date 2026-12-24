import PokeTrainerLabData
import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// "La mia collezione": all owned cards, artwork protagonist, in a
/// lazy mosaic (default) or list. Search matches name, collector
/// number and illustrator; filters, variant grouping and sorting
/// (price, date added, set, name) live in the toolbar/sheet; tap
/// opens the card detail. Reached from Home and from Profilo.
/// Loading is a shimmer skeleton, never a spinner; every color comes
/// from the active theme palette so the screen follows theme switches
/// instantly.
struct MyCollectionView: View {
    @Environment(\.appTheme) private var appTheme
    @State private var presentation: ExpansionPresentation
    @State private var binderPage = 0
    @State private var isPresentationSheetPresented = false
    private let presentationStore = ExpansionPresentationStore()
    @State private var viewModel: MyCollectionViewModel
    @State private var isFiltersPresented = false

    private struct CardRoute: Hashable {
        let id: String
        let language: CardLanguage

        init(_ summary: CardSummary) {
            id = summary.id
            language = summary.language
        }
    }

    private let cardRepository: CardRepository
    private let cardSetRepository: (any CardSetRepository)?
    private let cardOwnershipRepository: CardOwnershipRepository
    private let deckRepository: DeckRepository?
    private let logger: AppLogger?

    init(
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository,
        cardSetRepository: (any CardSetRepository)? = nil,
        cardPricingRepository: (any CardPricingRepository)? = nil,
        deckRepository: DeckRepository? = nil,
        preferredLanguage: CardLanguage = .appDefault,
        logger: AppLogger? = nil
    ) {
        let saved = presentationStore.load(scope: "myCollection", ownedCollection: true)
        _presentation = State(initialValue: saved)
        _binderPage = State(initialValue: saved.binder.rememberPage ? presentationStore.page(scope: "myCollection") : 0)
        self.cardRepository = cardRepository
        self.cardSetRepository = cardSetRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.logger = logger
        _viewModel = State(
            initialValue: MyCollectionViewModel(
                cardRepository: cardRepository,
                cardOwnershipRepository: cardOwnershipRepository,
                cardSetRepository: cardSetRepository,
                cardPricingRepository: cardPricingRepository,
                preferredLanguage: preferredLanguage,
                logger: logger
            )
        )
    }

    var body: some View {
        content
            .background(appTheme.palette.background)
            .navigationTitle(L10n.MyCollection.title)
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: Bindable(viewModel).searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: L10n.MyCollection.searchPrompt
            )
            .sheet(isPresented: $isPresentationSheetPresented) {
                CardBrowserPresentationSheet(
                    presentation: $presentation,
                    sampleSlots: Array(viewModel.visibleItems.prefix(25)),
                    ownedSlotIDs: Set(viewModel.visibleItems.map(\.id)), isExpansion: false
                )
            }
            .onChange(of: presentation) { _, value in
                presentationStore.save(value, scope: "myCollection")
                presentationStore.savePage(value.binder.rememberPage ? binderPage : 0, scope: "myCollection")
            }
            .onChange(of: binderPage) { _, value in
                if presentation.binder.rememberPage { presentationStore.savePage(value, scope: "myCollection") }
            }
            .onChange(of: viewModel.searchText) { _, _ in binderPage = 0 }
            .toolbar { toolbarContent }
            .sheet(isPresented: $isFiltersPresented) {
                MyCollectionFiltersSheet(viewModel: viewModel)
            }
            .task { await viewModel.load() }
            .onReceive(NotificationCenter.default.publisher(for: .userDataSyncDidApply).receive(on: DispatchQueue.main)) { _ in
                Task { await viewModel.load() }
            }
            .onDisappear { viewModel.cancelDisplayWork() }
            .refreshable { await viewModel.load() }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                isFiltersPresented = true
            } label: {
                Image(
                    systemName: viewModel.filters.activeCount > 0
                        ? "line.3.horizontal.decrease.circle.fill"
                        : "line.3.horizontal.decrease.circle"
                )
            }
            .accessibilityLabel(
                viewModel.filters.activeCount > 0
                    ? L10n.Collection.optionsActiveFilters(viewModel.filters.activeCount)
                    : L10n.Common.filters
            )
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
                .accessibilityIdentifier("myCollection.presentation.open")
                Menu {
                    ForEach(MyCollectionSort.allCases, id: \.self) { sort in
                        Button {
                            viewModel.sort = sort
                        } label: {
                            if viewModel.sort == sort {
                                Label(sort.label, systemImage: "checkmark")
                            } else {
                                Text(sort.label)
                            }
                        }
                    }
                    Divider()
                    Button {
                        viewModel.toggleSortDirection()
                    } label: {
                        Label {
                            Text(
                                verbatim: "\(L10n.MyCollection.sortDirection): "
                                    + (viewModel.ascending
                                        ? L10n.MyCollection.ascending
                                        : L10n.MyCollection.descending)
                            )
                        } icon: {
                            Image(
                                systemName: viewModel.ascending
                                    ? "arrow.up" : "arrow.down"
                            )
                        }
                    }
                } label: {
                    Label(L10n.Collection.sort, systemImage: "arrow.up.arrow.down")
                }
            }
        }
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if !viewModel.hasLoadedOnce {
            ScrollView {
                PTLCardSkeletonGrid()
                    .padding(PTLSpacing.md)
            }
            .accessibilityHidden(true)
        } else if let errorMessage = viewModel.errorMessage, viewModel.entries.isEmpty {
            PTLStateView(
                PTLStateContent(
                    kind: .error,
                    title: L10n.MyCollection.loadError,
                    message: errorMessage
                )
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if viewModel.entries.isEmpty {
            PTLStateView(
                PTLStateContent(
                    kind: .empty,
                    title: L10n.MyCollection.emptyTitle,
                    message: L10n.MyCollection.emptyMessage
                )
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: PTLSpacing.section) {
                    if viewModel.showsShowcase, let featured = viewModel.showcase.featured {
                        MyCollectionShowcaseView(
                            featured: featured,
                            recent: viewModel.showcase.recent,
                            featuredProgress: viewModel.featuredProgress,
                            nearComplete: viewModel.nearComplete,
                            cardDestination: { detail(for: CardRoute($0.summary)) },
                            setDestination: { set in
                                ExpansionFamilyView(
                                    set: set,
                                    cardSetRepository: cardSetRepository,
                                    cardRepository: cardRepository,
                                    cardOwnershipRepository: cardOwnershipRepository,
                                    deckRepository: deckRepository,
                                    logger: logger
                                )
                            }
                        )
                    }
                    headerCard
                    groupingPicker
                    resultsLine
                    if viewModel.displayItems.isEmpty {
                        PTLStateView(
                            PTLStateContent(
                                kind: .noResults,
                                title: L10n.MyCollection.noResultsTitle,
                                message: L10n.MyCollection.noResultsMessage
                            )
                        )
                        .padding(.top, PTLSpacing.lg)
                    } else {
                        cardsGrid
                    }
                    if viewModel.hasMorePages {
                        Text(
                            L10n.MyCollection.showing(
                                shown: viewModel.visibleItems.count,
                                total: viewModel.displayItems.count
                            )
                        )
                        .font(PTLTypography.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, PTLSpacing.sm)
                    }
                }
                .padding(.horizontal, PTLSpacing.screen)
                .padding(.vertical, PTLSpacing.md)
                .frame(maxWidth: 900)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            Text(
                L10n.MyCollection.summary(
                    copies: viewModel.totalCopies,
                    printings: viewModel.totalPrintings
                )
            )
            .font(.headline.weight(.semibold))
            .foregroundStyle(appTheme.palette.textPrimary)

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: PTLSpacing.sm) { estimatedValue }
                VStack(alignment: .leading, spacing: PTLSpacing.xxs) { estimatedValue }
            }
            Text(
                L10n.Profile.pricedCopies(
                    priced: viewModel.pricedCopies,
                    total: viewModel.totalCopies
                )
            )
            .font(.caption)
            .foregroundStyle(appTheme.palette.textSecondary)
        }
        .padding(.vertical, PTLSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var estimatedValue: some View {
        Text(L10n.MyCollection.estimatedValue)
            .font(.subheadline)
            .foregroundStyle(appTheme.palette.textSecondary)
        Text(verbatim: viewModel.estimatedValueEUR.formatted(.currency(code: "EUR")))
            .font(.title2.weight(.semibold).monospacedDigit())
            .foregroundStyle(appTheme.palette.accentText)
    }

    private var groupingPicker: some View {
        Picker(
            L10n.MyCollection.groupingAccessibility,
            selection: Bindable(viewModel).grouping
        ) {
            Text(L10n.MyCollection.grouped).tag(MyCollectionGrouping.grouped)
            Text(L10n.MyCollection.separate).tag(MyCollectionGrouping.separate)
        }
        .pickerStyle(.segmented)
        .accessibilityLabel(L10n.MyCollection.groupingAccessibility)
    }

    private var resultsLine: some View {
        HStack(spacing: PTLSpacing.sm) {
            Text(
                L10n.MyCollection.results(
                    items: viewModel.displayItems.count,
                    copies: viewModel.filteredCopies
                )
            )
            .font(PTLTypography.caption)
            .foregroundStyle(appTheme.palette.textSecondary)
            Spacer()
            if viewModel.filters.activeCount > 0 {
                Button(L10n.Common.reset) {
                    viewModel.resetFilters()
                }
                .font(PTLTypography.captionSemibold)
                .foregroundStyle(appTheme.palette.accentText)
            }
        }
    }

    // MARK: - Presentations (lazy + paginated prefix)

    /// Reuse the catalog renderer without replacing the collection's
    /// ownership grouping, sorting, filter or incremental data loading.
    private var cardsGrid: some View {
        let items = Array(viewModel.visibleItems)
        let ownership = Dictionary(uniqueKeysWithValues: items.map { item in
            (item.id, CardCollectionSlotOwnershipSummary(
                slotID: item.id, ownedVariantsCount: item.variantCount,
                totalVariantsCount: item.variantCount, totalOwnedCopiesCount: item.totalCopies
            ))
        })
        return CardBrowserContent(
            slots: items, ownership: ownership, presentation: presentation, page: $binderPage,
            identifierPrefix: "myCollection.card", destination: { detail(for: CardRoute($0.representative.summary)) },
            onAppearSlot: { viewModel.loadMoreIfNeeded(currentItemID: $0.id) }
        )
    }

    private func detail(for route: CardRoute) -> some View {
        CardDetailView(
            cardID: route.id,
            cardLanguage: route.language,
            browseCards: viewModel.visibleItems.map { $0.representative.summary },
            cardRepository: cardRepository,
            cardOwnershipRepository: cardOwnershipRepository,
            deckRepository: deckRepository,
            logger: logger
        )
    }
}

extension MyCollectionSort {
    var label: String {
        switch self {
        case .price: L10n.MyCollection.Sort.price
        case .dateAdded: L10n.MyCollection.Sort.dateAdded
        case .set: L10n.MyCollection.Sort.set
        case .name: L10n.MyCollection.Sort.name
        }
    }
}
