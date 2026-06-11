import Foundation

struct AppDependencyContainer {
    let cardRepository: CardRepository
    let cardSetRepository: CardSetRepository
    let cardOwnershipRepository: CardOwnershipRepository
    let deckRepository: DeckRepository
    let expansionMetadataCacheStore: ExpansionMetadataCacheStore?
    let expansionViewPreferencesStore: ExpansionViewPreferencesStore
    let logger: AppLogger

    init(environment: AppEnvironment = .bundled) {
        let logger = ConsoleAppLogger()
        self.logger = logger

        let expansionMetadataCacheStore = try? FileExpansionMetadataCacheStore()
        expansionViewPreferencesStore = UserDefaultsExpansionViewPreferencesStore()
        self.expansionMetadataCacheStore = expansionMetadataCacheStore
        cardOwnershipRepository = (
            try? FileCardOwnershipRepository()
        ) ?? InMemoryCardOwnershipRepository()
        deckRepository = (try? FileDeckRepository()) ?? InMemoryDeckRepository()

        switch environment {
        case .bundled:
            cardRepository = MockCardRepository()
            cardSetRepository = MockCardSetRepository()

        case .remoteCached:
            let cacheStore = try? FileMalieCacheStore()
            let httpClient = URLSessionMalieHTTPClient()
            let endpointBuilder = MalieEndpointBuilder()

            cardSetRepository = MalieRemoteCardSetRepository(
                loader: MalieRemoteSetIndexLoader(
                    endpointBuilder: endpointBuilder,
                    httpClient: httpClient,
                    cacheStore: cacheStore
                )
            )

            cardRepository = MalieRemoteCardRepository(
                expansionLoader: MalieRemoteExpansionLoader(
                    endpointBuilder: endpointBuilder,
                    httpClient: httpClient,
                    cacheStore: cacheStore,
                    logger: logger
                )
            )
        }
    }

    init(
        cardRepository: CardRepository,
        cardSetRepository: CardSetRepository,
        cardOwnershipRepository: CardOwnershipRepository = InMemoryCardOwnershipRepository(),
        deckRepository: DeckRepository = InMemoryDeckRepository(),
        expansionMetadataCacheStore: ExpansionMetadataCacheStore? = nil,
        expansionViewPreferencesStore: ExpansionViewPreferencesStore = UserDefaultsExpansionViewPreferencesStore(),
        logger: AppLogger = ConsoleAppLogger()
    ) {
        self.cardRepository = cardRepository
        self.cardSetRepository = cardSetRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.expansionMetadataCacheStore = expansionMetadataCacheStore
        self.expansionViewPreferencesStore = expansionViewPreferencesStore
        self.logger = logger
    }

    func makePreloadExpansionMetadataUseCase() -> PreloadExpansionMetadataUseCase {
        PreloadExpansionMetadataUseCase(
            cardRepository: cardRepository,
            resolveExpansionMetadataUseCase: ResolveExpansionMetadataUseCase(
                cacheStore: expansionMetadataCacheStore
            ),
            logger: logger
        )
    }

    func makeResolveExpansionMetadataUseCase() -> ResolveExpansionMetadataUseCase {
        ResolveExpansionMetadataUseCase(
            cacheStore: expansionMetadataCacheStore
        )
    }
}
