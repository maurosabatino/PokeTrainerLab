import Foundation

struct AppDependencyContainer {
    let cardRepository: CardRepository
    let cardSetRepository: CardSetRepository
    let cardOwnershipRepository: CardOwnershipRepository
    let deckRepository: DeckRepository
    let expansionMetadataCacheStore: ExpansionMetadataCacheStore?
    let expansionViewPreferencesStore: ExpansionViewPreferencesStore
    let syncStateRepository: SyncStateRepository
    let userProfileRepository: any UserProfileRepository
    let logger: AppLogger
    let imageDiskCache: ImageDiskCache?

    let database: AppDatabase
    private let dataCacheStore: FileDataCacheStore?

    init(environment: AppEnvironment = .bundled) {
        let logger = ConsoleAppLogger()
        self.logger = logger

        do {
            expansionMetadataCacheStore = try FileExpansionMetadataCacheStore()
        } catch {
            logger.warning("FileExpansionMetadataCacheStore init failed, metadata will not be cached: \(error)")
            expansionMetadataCacheStore = nil
        }

        expansionViewPreferencesStore = ExpansionViewPrefsStore()
        syncStateRepository = UserDefaultsSyncStateRepository()
        userProfileRepository = UserDefaultsUserProfileRepository()

        do {
            cardOwnershipRepository = try FileCardOwnershipRepository()
        } catch {
            logger.warning("FileCardOwnershipRepository init failed, using in-memory: \(error)")
            cardOwnershipRepository = InMemoryCardOwnershipRepository()
        }

        do {
            deckRepository = try FileDeckRepository()
        } catch {
            logger.warning("FileDeckRepository init failed, using in-memory: \(error)")
            deckRepository = InMemoryDeckRepository()
        }

        let cachesURL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first

        switch environment {
        case .bundled:
            dataCacheStore = nil
            imageDiskCache = nil
            do {
                database = try AppDatabase.makeEmpty()
            } catch {
                preconditionFailure("Cannot create in-memory AppDatabase: \(error)")
            }
            cardRepository = MockCardRepository()
            cardSetRepository = MockCardSetRepository()

        case .remoteCached:
            let cacheStore: FileDataCacheStore?
            do {
                cacheStore = try FileDataCacheStore()
            } catch {
                logger.warning("FileDataCacheStore init failed, remote data will not be cached: \(error)")
                cacheStore = nil
            }
            dataCacheStore = cacheStore

            if let imageDir = cachesURL?.appendingPathComponent("ImageCache", isDirectory: true) {
                imageDiskCache = ImageDiskCache(directory: imageDir)
            } else {
                imageDiskCache = nil
                logger.warning("ImageDiskCache: cannot resolve caches directory")
            }

            do {
                let db = try AppDatabase.makeShared()
                database = db
                cardSetRepository = GRDBCardSetRepository(database: db)
                cardRepository = GRDBCardRepository(database: db, userProfileRepository: userProfileRepository, logger: logger)
            } catch {
                preconditionFailure("Cannot create AppDatabase: \(error)")
            }
        }
    }

    init(
        cardRepository: CardRepository,
        cardSetRepository: CardSetRepository,
        cardOwnershipRepository: CardOwnershipRepository = InMemoryCardOwnershipRepository(),
        deckRepository: DeckRepository = InMemoryDeckRepository(),
        expansionMetadataCacheStore: ExpansionMetadataCacheStore? = nil,
        expansionViewPreferencesStore: ExpansionViewPreferencesStore = ExpansionViewPrefsStore(),
        syncStateRepository: SyncStateRepository = UserDefaultsSyncStateRepository(),
        userProfileRepository: any UserProfileRepository = UserDefaultsUserProfileRepository(),
        imageDiskCache: ImageDiskCache? = nil,
        logger: AppLogger = ConsoleAppLogger()
    ) {
        self.cardRepository = cardRepository
        self.cardSetRepository = cardSetRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.expansionMetadataCacheStore = expansionMetadataCacheStore
        self.expansionViewPreferencesStore = expansionViewPreferencesStore
        self.syncStateRepository = syncStateRepository
        self.userProfileRepository = userProfileRepository
        self.imageDiskCache = imageDiskCache
        self.logger = logger
        do {
            database = try AppDatabase.makeEmpty()
        } catch {
            preconditionFailure("Cannot create in-memory AppDatabase: \(error)")
        }
        dataCacheStore = nil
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
        ResolveExpansionMetadataUseCase(cacheStore: expansionMetadataCacheStore)
    }

    func makeCatalogBuilder() -> DynamicSetCatalogBuilder {
        let httpClient = URLSessionHTTPDataClient()
        let malieEndpointBuilder = MalieEndpointBuilder()
        return DynamicSetCatalogBuilder(
            malieSetIndexLoader: MalieRemoteSetIndexLoader(
                endpointBuilder: malieEndpointBuilder,
                httpClient: httpClient,
                cacheStore: dataCacheStore
            ),
            httpClient: httpClient,
            endpointBuilder: TCGDexEndpointBuilder(),
            cacheStore: dataCacheStore,
            logger: logger
        )
    }

    func makeInitialSyncUseCase() -> InitialSyncUseCase {
        InitialSyncUseCase(
            database: database,
            catalogBuilder: makeCatalogBuilder(),
            syncStateRepository: syncStateRepository,
            logger: logger
        )
    }

    func makeSetCardDownloadUseCase() -> SetCardDownloadUseCase {
        let httpClient = URLSessionHTTPDataClient()
        let malieEndpointBuilder = MalieEndpointBuilder()
        return SetCardDownloadUseCase(
            database: database,
            expansionLoader: MalieRemoteExpansionLoader(
                endpointBuilder: malieEndpointBuilder,
                httpClient: httpClient,
                cacheStore: dataCacheStore,
                logger: logger
            ),
            tcgDexLoader: TCGDexRemoteExpansionLoader(
                httpClient: httpClient,
                cacheStore: dataCacheStore,
                logger: logger
            ),
            logger: logger
        )
    }

    func makeChangeLanguageUseCase() -> ChangeLanguageUseCase {
        ChangeLanguageUseCase(
            database: database,
            catalogBuilder: makeCatalogBuilder(),
            setCardDownloadUseCase: makeSetCardDownloadUseCase(),
            userProfileRepository: userProfileRepository
        )
    }

    func makeImagePrefetchUseCase() -> ImagePrefetchUseCase? {
        guard let imageDiskCache else { return nil }
        return ImagePrefetchUseCase(cardRepository: cardRepository, imageCache: imageDiskCache, logger: logger)
    }

    func eraseDatabase() throws {
        try database.resetAndRemigrate()
    }
}
