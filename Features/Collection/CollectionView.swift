import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem
import UIKit

struct CollectionView: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.deepCollectionRepository) private var deepCollectionRepository
    @Environment(\.cardPricingRepository) private var cardPricingRepository
    @PTLStoredLayout("collectionSets") private var layout
    @State private var viewModel: CollectionViewModel
    @FocusState private var catalogSearchFocused: Bool
    @State private var expansionPath: [ExpansionCatalogRoute] = []
    @State private var pocketCatalog: PocketCatalog?
    @State private var pocketError = false
    private let pocketRepository: (any PocketCatalogRepository)?
    @State private var queuedExpansion: CardSet?
    @State private var isScannerPresented = false
    @State private var isDeepCollectionPresented = false
    @State private var isSweepPresented = false
    private let imagePrefetchCoordinator: ImagePrefetchCoordinator

    private let cardRepository: CardRepository
    private let logger: AppLogger?
    private let expansionViewPreferencesStore: ExpansionViewPreferencesStore?
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let deckRepository: DeckRepository?
    private let syncOrchestrator: (any CardSyncService)?
    private let backgroundCardSyncCoordinator: BackgroundCardSyncCoordinator?
    private let offlineDownloads: OfflineDownloadManager?
    private let language: CardLanguage

    init(
        cardRepository: CardRepository,
        cardSetRepository: CardSetRepository,
        pocketRepository: (any PocketCatalogRepository)? = nil,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository? = nil,
        preloadExpansionMetadataUseCase: PreloadExpansionMetadataUseCase? = nil,
        expansionViewPreferencesStore: ExpansionViewPreferencesStore? = nil,
        imagePrefetchCoordinator: ImagePrefetchCoordinator,
        syncOrchestrator: (any CardSyncService)? = nil,
        backgroundCardSyncCoordinator: BackgroundCardSyncCoordinator? = nil,
        offlineDownloads: OfflineDownloadManager? = nil,
        language: CardLanguage = .appDefault,
        logger: AppLogger? = nil
    ) {
        self.cardRepository = cardRepository
        self.pocketRepository = pocketRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.expansionViewPreferencesStore = expansionViewPreferencesStore
        self.imagePrefetchCoordinator = imagePrefetchCoordinator
        self.syncOrchestrator = syncOrchestrator
        self.backgroundCardSyncCoordinator = backgroundCardSyncCoordinator
        self.offlineDownloads = offlineDownloads
        self.language = language
        self.logger = logger

        _viewModel = State(
            initialValue: CollectionViewModel(
                cardRepository: cardRepository,
                cardSetRepository: cardSetRepository,
                cardOwnershipRepository: cardOwnershipRepository,
                preloadExpansionMetadataUseCase: preloadExpansionMetadataUseCase,
                language: language,
                logger: logger
            )
        )
    }

    var body: some View {
        NavigationStack(path: $expansionPath) {
            Group {
                content
            }
            .navigationTitle(L10n.Common.Tab.expansions)
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: ExpansionCatalogRoute.self) { route in
                switch route {
                case let .physical(set):
                    ExpansionView(
                    set: set,
                    cardRepository: cardRepository,
                    cardOwnershipRepository: cardOwnershipRepository,
                    deckRepository: deckRepository,
                    syncOrchestrator: syncOrchestrator,
                    preferencesStore: expansionViewPreferencesStore,
                    logger: logger,
                    offlineDownloads: offlineDownloads
                    )
                case let .pocketSet(code):
                    if let set = pocketCatalog?.sets.first(where: { $0.code == code }) {
                        PocketSetView(set: set)
                    }
                case let .pocketCard(code, number):
                    if let set = pocketCatalog?.sets.first(where: { $0.code == code }),
                       let card = set.cards.first(where: { $0.number == number }) {
                        PocketCardDetailView(set: set, card: card)
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidHideNotification)) { _ in
                openQueuedExpansion()
            }
            .task(id: queuedExpansion) {
                guard queuedExpansion != nil else { return }
                // A hardware keyboard can change focus without emitting keyboardDidHide.
                do {
                    try await Task.sleep(for: .milliseconds(500))
                    openQueuedExpansion()
                } catch is CancellationError {
                    // A keyboard notification may have already opened the destination.
                } catch {}
            }
            .toolbar {
                AppTopBarToolbarContent()
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                ToolbarItem(placement: .topBarTrailing) {
                    AppOverflowMenu {
                        PTLLayoutPicker(
                            layout: $layout,
                            viewLabel: L10n.Common.view,
                            listLabel: L10n.Common.layoutList,
                            gridLabel: L10n.Common.layoutGrid
                        )
                        Button {
                            isScannerPresented = true
                        } label: {
                            Label(L10n.CardScanner.entry, systemImage: "camera.viewfinder")
                        }
                        Button {
                            isSweepPresented = true
                        } label: {
                            Label(L10n.Deep.Sweep.entry, systemImage: "rectangle.stack.badge.plus")
                        }
                        Button {
                            isDeepCollectionPresented = true
                        } label: {
                            Label(L10n.Deep.entry, systemImage: "tray.full")
                        }
                        Menu {
                            ForEach(CollectionSortMode.allCases, id: \.self) { mode in
                                Button {
                                    viewModel.sortMode = mode
                                } label: {
                                    if viewModel.sortMode == mode {
                                        Label(mode.label, systemImage: "checkmark")
                                    } else {
                                        Text(mode.label)
                                    }
                                }
                            }
                        } label: {
                            Label(L10n.Collection.sort, systemImage: "arrow.up.arrow.down")
                        }
                    }
                }
            }
            .sheet(isPresented: $isDeepCollectionPresented) {
                NavigationStack {
                    DeepCollectionView(
                        deepRepository: deepCollectionRepository,
                        cardRepository: cardRepository,
                        cardOwnershipRepository: cardOwnershipRepository,
                        deckRepository: deckRepository,
                        cardPricingRepository: cardPricingRepository,
                        language: language,
                        logger: logger
                    )
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(L10n.Common.close) {
                                isDeepCollectionPresented = false
                            }
                        }
                    }
                }
            }
            .sheet(isPresented: $isSweepPresented) {
                CardScannerView(
                    cardRepository: cardRepository,
                    cardOwnershipRepository: cardOwnershipRepository,
                    deckRepository: deckRepository,
                    preferredLanguage: language,
                    logger: logger,
                    startsInSweepMode: true
                )
            }
            .sheet(isPresented: $isScannerPresented) {
                CardScannerView(
                    cardRepository: cardRepository,
                    cardOwnershipRepository: cardOwnershipRepository,
                    deckRepository: deckRepository,
                    preferredLanguage: language,
                    logger: logger
                )
            }
            .task {
                await viewModel.load()
            }
            .task(id: viewModel.catalogScope) {
                if viewModel.catalogScope == .pocket {
                    if pocketCatalog == nil, let pocketRepository {
                        do {
                            let catalog = try await pocketRepository.catalog()
                            try Task.checkCancellation()
                            pocketCatalog = catalog
                            pocketError = false
                        } catch is CancellationError {} catch {
                            pocketError = true
                        }
                    }
                } else {
                    await viewModel.enrichJapaneseIfNeeded()
                }
            }
        }
    }

    private func openExpansion(_ set: CardSet) {
        guard expansionPath.isEmpty, queuedExpansion == nil else { return }
        guard catalogSearchFocused else {
            expansionPath.append(.physical(set))
            return
        }
        // Don't mount the detail's search field while the catalog's field is
        // still giving up keyboard focus. Preserve the query when going back.
        queuedExpansion = set
        catalogSearchFocused = false
    }

    private func openQueuedExpansion() {
        guard let set = queuedExpansion, !catalogSearchFocused else { return }
        queuedExpansion = nil
        expansionPath.append(.physical(set))
    }

    /// Avoid overlapping the navigation bar's native search controller
    /// with the next screen's native search controller during a push.
    private var catalogSearchField: some View {
        HStack(spacing: PTLSpacing.sm) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(appTheme.palette.textSecondary)
                .accessibilityHidden(true)
            TextField(L10n.Collection.searchPrompt, text: Bindable(viewModel).searchText)
                .focused($catalogSearchFocused)
                .submitLabel(.search)
                .onSubmit { catalogSearchFocused = false }
                .accessibilityIdentifier("expansions.catalog.search")
            if !viewModel.searchText.isEmpty {
                Button {
                    viewModel.searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.Common.reset)
            }
        }
        .padding(.horizontal, PTLSpacing.md)
        .frame(minHeight: 44)
        .background(appTheme.palette.surfaceMuted, in: RoundedRectangle(cornerRadius: appTheme.cornerRadius))
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PTLSpacing.section) {
                catalogSearchField
                if viewModel.hasJapaneseSets || pocketRepository != nil {
                    Picker(
                        L10n.Collection.Catalog.scopeAccessibility,
                        selection: Bindable(viewModel).catalogScope
                    ) {
                        ForEach(CollectionCatalogScope.allCases.filter { scope in
                            (scope != .japanese || viewModel.hasJapaneseSets) && (scope != .pocket || pocketRepository != nil)
                        }, id: \.self) { scope in
                            Text(scope.label).tag(scope)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityLabel(L10n.Collection.Catalog.scopeAccessibility)
                }

                if viewModel.catalogScope == .pocket {
                    if let pocketCatalog {
                        PocketCatalogBrowser(catalog: pocketCatalog, search: viewModel.searchText, sortMode: viewModel.sortMode)
                    } else if pocketError {
                        Text("Catalogo Pocket non disponibile.")
                    } else {
                        ProgressView("Caricamento Pocket")
                    }
                } else {
                CollectionOverviewHeader(
                    viewModel: viewModel,
                    syncCoordinator: backgroundCardSyncCoordinator,
                    imagePrefetchCoordinator: imagePrefetchCoordinator
                )

                if viewModel.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                   viewModel.sortMode == .releaseDate,
                   let summary = viewModel.filteredGroupedSummaries.first?.1.first {
                    Button { openExpansion(summary.cardSet) } label: {
                        CollectionFeaturedSetView(summary: summary)
                    }
                    .buttonStyle(PTLPressedButtonStyle())
                    .accessibilityIdentifier("expansions.featured")
                }

                if let errorMessage = viewModel.errorMessage, viewModel.groupedSummaries.isEmpty {
                    PTLStateView(
                        PTLStateContent(
                            kind: .error,
                            title: L10n.Collection.State.loadExpansionsError,
                            message: errorMessage
                        )
                    )
                    .padding(.top, PTLSpacing.lg)
                } else if viewModel.groupedSummaries.isEmpty, viewModel.isLoading {
                    skeletonList
                } else if viewModel.filteredGroupedSummaries.isEmpty {
                    PTLStateView(
                        PTLStateContent(
                            kind: .noResults,
                            title: L10n.Collection.State.noExpansionsTitle,
                            message: L10n.Collection.State.noExpansionsMessage
                        )
                    )
                    .padding(.top, PTLSpacing.lg)
                } else {
                    setsList.onAppear {
                        PerformanceSignpost.event("Collection.GridAppeared")
                    }
                }
                }
            }
            .padding(
                .horizontal,
                layout == .grid ? PTLCardGridLayout.screenInset : PTLSpacing.screen
            )
            .padding(.top, PTLSpacing.md)
            .padding(.bottom, PTLSpacing.xl)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .background(appTheme.palette.background)
    }

    private var skeletonList: some View {
        LazyVStack(spacing: PTLSpacing.sm) {
            ForEach(0 ..< 6, id: \.self) { _ in
                PTLSkeletonCard()
            }
        }
    }

    /// List keeps the current presentation (single column, adaptive
    /// tiles in the album theme); grid is the fixed 3-column mosaic.
    private var setsColumns: [GridItem] {
        switch layout {
        case .grid:
            PTLCollectionLayout.gridColumns
        case .list:
            appTheme == .album
                ? [GridItem(.adaptive(minimum: 150), spacing: PTLCardGridLayout.columnSpacing)]
                : [GridItem(.flexible())]
        }
    }

    private func seriesHeaderName(series: Series, summaries: [CollectionSetSummary]) -> String {
        if summaries.first?.cardSet.language == .japanese, let english = series.japaneseEnglishName {
            return english
        }
        return series.name
    }

    private struct CatalogSection: Identifiable {
        struct ID: Hashable { let seriesID: String; let language: CardLanguage? }
        let series: Series
        let summaries: [CollectionSetSummary]
        var id: ID { ID(seriesID: series.id, language: summaries.first?.cardSet.language) }
    }

    private var setsList: some View {
        LazyVGrid(
            columns: setsColumns,
            spacing: layout == .grid ? PTLCardGridLayout.rowSpacing : PTLSpacing.md,
            pinnedViews: .sectionHeaders
        ) {
            ForEach(viewModel.filteredGroupedSummaries.map { CatalogSection(series: $0.0, summaries: $0.1) }) { group in
                let series = group.series
                let summaries = group.summaries
                Section {
                    ForEach(summaries) { summary in
                        Button { openExpansion(summary.cardSet) } label: {
                            if layout == .grid {
                                CollectionSetGridCellView(summary: summary)
                            } else {
                                CollectionSetCardView(summary: summary)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("expansions.set.\(summary.cardSet.code).\(summary.cardSet.language.identifier)")
                    }
                } header: {
                    Text(seriesHeaderName(series: series, summaries: summaries))
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(appTheme.palette.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, PTLSpacing.xs)
                        .background(appTheme.palette.background)
                }
            }
        }
    }
}

private struct CollectionOverviewHeader: View {
    @Environment(\.appTheme) private var appTheme
    let viewModel: CollectionViewModel
    let syncCoordinator: BackgroundCardSyncCoordinator?
    let imagePrefetchCoordinator: ImagePrefetchCoordinator

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
            Text(summaryText)
                .font(.subheadline)
                .foregroundStyle(appTheme.palette.textSecondary)

            if viewModel.isPreloadingMetadata {
                PTLInlineLoadingText(text: L10n.Common.loading)
                    .padding(.top, PTLSpacing.xxs)
            }

            if let progress = syncCoordinator?.progress {
                VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                    HStack {
                        PTLInlineLoadingText(text: phaseLabel(progress.phase))
                        Spacer()
                        Text(L10n.Collection.State.setsProgress(completed: progress.completed, total: progress.total))
                            .font(.caption)
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                    if !progress.currentSetName.isEmpty {
                        Text(verbatim: progress.currentSetName)
                            .font(.caption2)
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                    ProgressView(value: progress.fraction)
                        .tint(appTheme.palette.accent)
                }
                .padding(.top, PTLSpacing.xxs)
            }

            if let progress = imagePrefetchCoordinator.progress {
                VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                    HStack {
                        PTLInlineLoadingText(text: L10n.Collection.State.downloadingImages)
                        Spacer()
                        Text(verbatim: "\(progress.completed)/\(progress.total)")
                            .font(.caption)
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                    ProgressView(value: progress.fraction)
                        .tint(appTheme.palette.accent)
                }
                .padding(.top, PTLSpacing.xxs)
            }
        }
    }

    private func phaseLabel(_ phase: BackgroundCardSyncCoordinator.Progress.Phase) -> String {
        switch phase {
        case .cardData: L10n.Offline.information
        case .setBranding: L10n.Offline.branding
        case .cardImages: L10n.Offline.images
        }
    }

    private var summaryText: String {
        if !viewModel.searchText.isEmpty {
            return L10n.Collection.State.searchResultsSummary(
                results: viewModel.filteredSetsCount,
                expansions: viewModel.totalSetsCount
            )
        }

        if viewModel.metadataFailuresCount > 0 {
            return L10n.Collection.State.partialDetailsSummary(expansions: viewModel.scopedSetsCount)
        }

        return L10n.Collection.State.expansionsAvailable(viewModel.scopedSetsCount)
    }
}

/// Highlights the newest visible set without changing the catalog's own
/// scope, sorting or search. Uses the same locale-aware art chain as rows.
private struct CollectionFeaturedSetView: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let summary: CollectionSetSummary

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: theme.cornerRadius)
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PTLSpacing.md))
            : AnyLayout(HStackLayout(alignment: .center, spacing: PTLSpacing.md))
        layout {
            VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                Text(summary.cardSet.displayName)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(theme.palette.heroText)
                    .fixedSize(horizontal: false, vertical: true)
                if let secondaryName = summary.cardSet.secondaryName {
                    Text(verbatim: secondaryName)
                        .font(.subheadline)
                        .foregroundStyle(theme.palette.heroSecondary)
                }
                if let ownership = summary.ownershipSummary, summary.totalCount > 0 {
                    let owned = ownership.ownedRegularSlotsCount
                    Text(L10n.MyCollection.setProgress(owned: owned, total: summary.totalCount))
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(theme.palette.heroSecondary)
                    ProgressView(value: min(1, Double(owned) / Double(summary.totalCount)))
                        .tint(theme.palette.heroText)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            SetBrandingView(cardSet: summary.cardSet)
                .frame(width: 104, height: 66)
                .padding(PTLSpacing.xs)
                .background(theme.palette.accentSoft, in: RoundedRectangle(cornerRadius: theme.gridCardRadius))
                .accessibilityHidden(true)
        }
        .padding(PTLSpacing.screen)
        .padding(.trailing, PTLSpacing.sm)
        .frame(maxWidth: .infinity, minHeight: 134, alignment: .leading)
        .background { PTLGradient.hero(for: theme) }
        .overlay(alignment: .topTrailing) {
            Image(systemName: "arrow.up.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(theme.palette.heroText)
                .padding(PTLSpacing.sm)
                .accessibilityHidden(true)
        }
        .clipShape(shape)
        .contentShape(shape)
        .accessibilityElement(children: .combine)
    }
}
