import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

struct CollectionView: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.deepCollectionRepository) private var deepCollectionRepository
    @Environment(\.cardPricingRepository) private var cardPricingRepository
    @PTLStoredLayout("collectionSets") private var layout
    @State private var viewModel: CollectionViewModel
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
        NavigationStack {
            Group {
                content
            }
            .navigationTitle(L10n.Appearance.collection)
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: CardSet.self) { set in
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
            }
            .searchable(
                text: Bindable(viewModel).searchText,
                placement: .automatic,
                prompt: L10n.Collection.searchPrompt
            )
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
                await viewModel.enrichJapaneseIfNeeded()
            }
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PTLSpacing.md) {
                if viewModel.hasJapaneseSets {
                    Picker(
                        L10n.Collection.Catalog.scopeAccessibility,
                        selection: Bindable(viewModel).catalogScope
                    ) {
                        ForEach(CollectionCatalogScope.allCases, id: \.self) { scope in
                            Text(scope.label).tag(scope)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityLabel(L10n.Collection.Catalog.scopeAccessibility)
                }

                myCollectionEntry

                CollectionOverviewHeader(
                    viewModel: viewModel,
                    syncCoordinator: backgroundCardSyncCoordinator,
                    imagePrefetchCoordinator: imagePrefetchCoordinator
                )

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
            .padding(
                .horizontal,
                layout == .grid ? PTLCardGridLayout.screenInset : PTLSpacing.md
            )
            .padding(.vertical, PTLSpacing.md)
        }
        .background(appTheme.palette.background)
    }

    /// Prominent entry to "La mia collezione" (all owned cards,
    /// artwork-first). Hidden only when no ownership repository is
    /// wired (previews), never faked.
    @ViewBuilder
    private var myCollectionEntry: some View {
        if let cardOwnershipRepository {
            NavigationLink {
                MyCollectionView(
                    cardRepository: cardRepository,
                    cardOwnershipRepository: cardOwnershipRepository,
                    cardPricingRepository: cardPricingRepository,
                    deckRepository: deckRepository,
                    preferredLanguage: language,
                    logger: logger
                )
            } label: {
                HStack(spacing: PTLSpacing.md) {
                    Image(systemName: "rectangle.stack.fill")
                        .font(.title3)
                        .foregroundStyle(appTheme.palette.onAccent)
                        .frame(width: 44, height: 44)
                        .background(appTheme.palette.accent, in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.MyCollection.title)
                            .font(PTLTypography.headline)
                            .foregroundStyle(appTheme.palette.textPrimary)
                        Text(L10n.MyCollection.entrySubtitle)
                            .font(.subheadline)
                            .foregroundStyle(appTheme.palette.textSecondary)
                            .lineLimit(2)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
                .padding(PTLSpacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .ptlCardSurface(
                    background: appTheme.palette.surface,
                    cornerRadius: appTheme.cornerRadius,
                    shadow: .gridCell
                )
                .contentShape(RoundedRectangle(cornerRadius: appTheme.cornerRadius))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("collection.myCollection")
        }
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

    private var setsList: some View {
        LazyVGrid(
            columns: setsColumns,
            spacing: layout == .grid ? PTLCardGridLayout.rowSpacing : PTLSpacing.md,
            pinnedViews: .sectionHeaders
        ) {
            ForEach(viewModel.filteredGroupedSummaries, id: \.0.id) { series, summaries in
                Section {
                    ForEach(summaries) { summary in
                        NavigationLink(value: summary.cardSet) {
                            if layout == .grid {
                                CollectionSetGridCellView(summary: summary)
                            } else {
                                CollectionSetCardView(summary: summary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text(seriesHeaderName(series: series, summaries: summaries))
                        .font(PTLTypography.title3)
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
                        .tint(appTheme.palette.accent(for: appTheme))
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
                        .tint(appTheme.palette.accent(for: appTheme))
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
