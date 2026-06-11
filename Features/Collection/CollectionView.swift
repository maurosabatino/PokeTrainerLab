import SwiftUI

struct CollectionView: View {
    @StateObject private var viewModel: CollectionViewModel

    private let cardRepository: CardRepository
    private let logger: AppLogger?
    private let expansionViewPreferencesStore: ExpansionViewPreferencesStore?
    private let cardOwnershipRepository: CardOwnershipRepository?

    init(
        cardRepository: CardRepository,
        cardSetRepository: CardSetRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        preloadExpansionMetadataUseCase: PreloadExpansionMetadataUseCase? = nil,
        expansionViewPreferencesStore: ExpansionViewPreferencesStore? = nil,
        logger: AppLogger? = nil
    ) {
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.expansionViewPreferencesStore = expansionViewPreferencesStore
        self.logger = logger

        _viewModel = StateObject(
            wrappedValue: CollectionViewModel(
                cardSetRepository: cardSetRepository,
                preloadExpansionMetadataUseCase: preloadExpansionMetadataUseCase,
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
                text: $viewModel.searchText,
                placement: .navigationBarDrawer(displayMode: .automatic),
                prompt: "Cerca espansione..."
            )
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
                   viewModel.summaries.isEmpty
                {
                    ContentUnavailableView(
                        "Non riesco a caricare le espansioni",
                        systemImage: "wifi.exclamationmark",
                        description: Text(errorMessage)
                    )
                    .padding(.top, PTLSpacing.lg)
                    // TODO: add empty view
                } else if viewModel.summaries.isEmpty, viewModel.isLoading {
                    skeletonList
                } else if viewModel.filteredSummaries.isEmpty {
                    ContentUnavailableView(
                        "Nessuna espansione trovata",
                        systemImage: "magnifyingglass",
                        description: Text("Prova a modificare la ricerca.")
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
            Text("Espansioni")
                .font(.title2.weight(.bold))

            Text(summaryText)
                .font(.subheadline)
                .foregroundStyle(PTLColors.secondaryText)

            if viewModel.isPreloadingMetadata {
                PTLInlineLoadingText(
                    text: "Aggiornamento dettagli \(viewModel.metadataLoadedCount)/\(viewModel.summaries.count)"
                )
                .padding(.top, PTLSpacing.xxs)
            }
        }
    }

    private var summaryText: String {
        if !viewModel.searchText.isEmpty {
            return "\(viewModel.filteredSummaries.count) risultati su \(viewModel.summaries.count) espansioni"
        }

        if viewModel.metadataFailuresCount > 0 {
            return "\(viewModel.summaries.count) espansioni · alcuni dettagli non aggiornati"
        }

        return "\(viewModel.summaries.count) espansioni disponibili"
    }

    private var setsList: some View {
        LazyVStack(spacing: PTLSpacing.sm) {
            ForEach(viewModel.filteredSummaries) { summary in
                NavigationLink {
                    ExpansionView(
                        set: summary.cardSet,
                        cardRepository: cardRepository,
                        cardOwnershipRepository: cardOwnershipRepository,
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
    }
}

#Preview("Light") {
    CollectionView(
        cardRepository: MockCardRepository(),
        cardSetRepository: MockCardSetRepository()
    )
}

#Preview("Dark") {
    CollectionView(
        cardRepository: MockCardRepository(),
        cardSetRepository: MockCardSetRepository()
    )
    .preferredColorScheme(.dark)
}
