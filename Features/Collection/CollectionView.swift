import SwiftUI
import PokeTrainerLabDomain
import PokeTrainerLabData

struct CollectionView: View {
    @State private var viewModel: CollectionViewModel
    private let imagePrefetchCoordinator: ImagePrefetchCoordinator

    private let cardRepository: CardRepository
    private let logger: AppLogger?
    private let expansionViewPreferencesStore: ExpansionViewPreferencesStore?
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let syncOrchestrator: SyncOrchestrator?
    private let backgroundCardSyncCoordinator: BackgroundCardSyncCoordinator?

    init(
        cardRepository: CardRepository,
        cardSetRepository: CardSetRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        preloadExpansionMetadataUseCase: PreloadExpansionMetadataUseCase? = nil,
        expansionViewPreferencesStore: ExpansionViewPreferencesStore? = nil,
        imagePrefetchCoordinator: ImagePrefetchCoordinator,
        syncOrchestrator: SyncOrchestrator? = nil,
        backgroundCardSyncCoordinator: BackgroundCardSyncCoordinator? = nil,
        language: CardLanguage = .appDefault,
        logger: AppLogger? = nil
    ) {
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.expansionViewPreferencesStore = expansionViewPreferencesStore
        self.imagePrefetchCoordinator = imagePrefetchCoordinator
        self.syncOrchestrator = syncOrchestrator
        self.backgroundCardSyncCoordinator = backgroundCardSyncCoordinator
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
            .navigationTitle("Collection")
            .searchable(
                text: Bindable(viewModel).searchText,
                placement: .navigationBarDrawer(displayMode: .automatic),
                prompt: "Cerca espansione..."
            )
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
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
                        Image(systemName: "arrow.up.arrow.down")
                    }
                }
            }
            .task {
                await viewModel.load()
            }
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PTLSpacing.md) {
                header

                if let errorMessage = viewModel.errorMessage,
                   viewModel.groupedSummaries.isEmpty
                {
                    ContentUnavailableView(
                        "Non riesco a caricare le espansioni",
                        systemImage: "wifi.exclamationmark",
                        description: Text(errorMessage)
                    )
                    .padding(.top, PTLSpacing.lg)
                } else if viewModel.groupedSummaries.isEmpty, viewModel.isLoading {
                    skeletonList
                } else if viewModel.filteredGroupedSummaries.isEmpty {
                    ContentUnavailableView(
                        "Nessuna espansione trovata",
                        systemImage: "magnifyingglass",
                        description: Text(verbatim: "Prova a modificare la ricerca.")
                    )
                    .padding(.top, PTLSpacing.lg)
                } else {
                    setsList
                }
            }
            .padding()
        }
        .background(PTLColors.appBackground)
    }

    private var skeletonList: some View {
        LazyVStack(spacing: PTLSpacing.sm) {
            ForEach(0 ..< 6, id: \.self) { _ in
                PTLSkeletonCard()
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
            Text(verbatim: "Espansioni")
                .font(.title2.weight(.bold))

            Text(summaryText)
                .font(.subheadline)
                .foregroundStyle(PTLColors.secondaryText)

            if viewModel.isPreloadingMetadata {
                PTLInlineLoadingText(
                    text: "Aggiornamento dettagli \(viewModel.metadataLoadedCount)/\(viewModel.totalSetsCount)"
                )
                .padding(.top, PTLSpacing.xxs)
            }

            if let progress = backgroundCardSyncCoordinator?.progress {
                VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                    HStack {
                        PTLInlineLoadingText(text: "Sincronizzazione carte")
                        Spacer()
                        Text(verbatim: "\(progress.completed)/\(progress.total) set")
                            .font(.caption)
                            .foregroundStyle(PTLColors.secondaryText)
                    }
                    if !progress.currentSetName.isEmpty {
                        Text(verbatim: progress.currentSetName)
                            .font(.caption2)
                            .foregroundStyle(PTLColors.secondaryText)
                    }
                    ProgressView(value: progress.fraction)
                        .tint(PTLColors.accent)
                }
                .padding(.top, PTLSpacing.xxs)
            }

            if let progress = imagePrefetchCoordinator.progress {
                VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                    HStack {
                        PTLInlineLoadingText(text: "Download immagini")
                        Spacer()
                        Text(verbatim: "\(progress.completed)/\(progress.total)")
                            .font(.caption)
                            .foregroundStyle(PTLColors.secondaryText)
                    }
                    ProgressView(value: progress.fraction)
                        .tint(PTLColors.accent)
                }
                .padding(.top, PTLSpacing.xxs)
            }
        }
    }

    private var summaryText: String {
        if !viewModel.searchText.isEmpty {
            return "\(viewModel.filteredSetsCount) risultati su \(viewModel.totalSetsCount) espansioni"
        }

        if viewModel.metadataFailuresCount > 0 {
            return "\(viewModel.totalSetsCount) espansioni · alcuni dettagli non aggiornati"
        }

        return "\(viewModel.totalSetsCount) espansioni disponibili"
    }

    private var setsList: some View {
        LazyVStack(spacing: PTLSpacing.lg, pinnedViews: .sectionHeaders) {
            ForEach(viewModel.filteredGroupedSummaries, id: \.0.id) { series, summaries in
                Section {
                    LazyVStack(spacing: PTLSpacing.sm) {
                        ForEach(summaries) { summary in
                            NavigationLink {
                                ExpansionView(
                                    set: summary.cardSet,
                                    cardRepository: cardRepository,
                                    cardOwnershipRepository: cardOwnershipRepository,
                                    syncOrchestrator: syncOrchestrator,
                                    preferencesStore: expansionViewPreferencesStore,
                                    logger: logger
                                )
                            } label: {
                                CollectionSetCardView(summary: summary)
                                    .ptlShadow(.subtle)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } header: {
                    Text(series.name)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(PTLColors.primaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, PTLSpacing.xs)
                        .background(PTLColors.appBackground)
                }
            }
        }
    }
}

