import Foundation

struct AppDependencyContainer {
    let cardRepository: CardRepository
    let cardSetRepository: CardSetRepository
    let cardOwnershipRepository: CardOwnershipRepository
    let deckRepository: DeckRepository
    let expansionMetadataCacheStore: ExpansionMetadataCacheStore?
    let expansionViewPreferencesStore: ExpansionViewPreferencesStore
    let syncStateRepository: SyncStateRepository
    let logger: AppLogger
    let imageDiskCache: ImageDiskCache?

    private let appDatabase: AppDatabase
    private let malieCacheStore: FileMalieCacheStore?

    init(environment: AppEnvironment = .bundled) {
        let logger = ConsoleAppLogger()
        self.logger = logger

        do {
            expansionMetadataCacheStore = try FileExpansionMetadataCacheStore()
        } catch {
            logger.warning("FileExpansionMetadataCacheStore init failed, metadata will not be cached: \(error)")
            expansionMetadataCacheStore = nil
        }

        expansionViewPreferencesStore = UserDefaultsExpansionViewPreferencesStore()
        syncStateRepository = UserDefaultsSyncStateRepository()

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

        let appSupportURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first

        switch environment {
        case .bundled:
            malieCacheStore = nil
            imageDiskCache = nil
            appDatabase = try! AppDatabase.makeEmpty()
            cardRepository = MockCardRepository()
            cardSetRepository = MockCardSetRepository()

        case .remoteCached:
            let cacheStore: FileMalieCacheStore?
            do {
                cacheStore = try FileMalieCacheStore()
            } catch {
                logger.warning("FileMalieCacheStore init failed, remote data will not be cached: \(error)")
                cacheStore = nil
            }
            malieCacheStore = cacheStore

            if let imageDir = appSupportURL?.appendingPathComponent("ImageCache", isDirectory: true) {
                imageDiskCache = ImageDiskCache(directory: imageDir)
            } else {
                imageDiskCache = nil
                logger.warning("ImageDiskCache: cannot resolve application support directory")
            }

            let httpClient = URLSessionMalieHTTPClient()
            let endpointBuilder = MalieEndpointBuilder()

            do {
                let db = try AppDatabase.makeShared()
                appDatabase = db
                cardSetRepository = GRDBCardSetRepository(database: db)
                cardRepository = GRDBCardRepository(database: db)
            } catch {
                logger.warning("AppDatabase init failed, falling back to Malie remote: \(error)")
                appDatabase = try! AppDatabase.makeEmpty()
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
    }

    init(
        cardRepository: CardRepository,
        cardSetRepository: CardSetRepository,
        cardOwnershipRepository: CardOwnershipRepository = InMemoryCardOwnershipRepository(),
        deckRepository: DeckRepository = InMemoryDeckRepository(),
        expansionMetadataCacheStore: ExpansionMetadataCacheStore? = nil,
        expansionViewPreferencesStore: ExpansionViewPreferencesStore = UserDefaultsExpansionViewPreferencesStore(),
        syncStateRepository: SyncStateRepository = UserDefaultsSyncStateRepository(),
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
        self.imageDiskCache = imageDiskCache
        self.logger = logger
        self.appDatabase = try! AppDatabase.makeEmpty()
        self.malieCacheStore = nil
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

    func makeInitialSyncUseCase() -> InitialSyncUseCase {
        InitialSyncUseCase(
            database: appDatabase,
            expansionLoader: MalieRemoteExpansionLoader(
                endpointBuilder: MalieEndpointBuilder(),
                httpClient: URLSessionMalieHTTPClient(),
                cacheStore: malieCacheStore,
                logger: logger
            ),
            syncStateRepository: syncStateRepository,
            logger: logger
        )
    }

    func makeImagePrefetchUseCase() -> ImagePrefetchUseCase? {
        guard let imageDiskCache else { return nil }
        return ImagePrefetchUseCase(cardRepository: cardRepository, imageCache: imageDiskCache, logger: logger)
    }

    func makeOwnershipMigrationUseCase() -> OwnershipMigrationUseCase {
        OwnershipMigrationUseCase(
            source: cardOwnershipRepository,
            database: appDatabase,
            userDefaults: .standard
        )
    }
}
