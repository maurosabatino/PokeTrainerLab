import Foundation
import PokeTrainerLabData
import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem

/// Composition root. Builds concrete infrastructure (`PokeTrainerLabData` GRDB
/// repositories, image cache, user-defaults stores) and exposes Domain-shaped
/// protocols + use-case factories to the SwiftUI layer.
///
/// Two environments:
/// - `.remoteCached` — production. GRDB on disk + TCGDex network data source.
/// - `.bundled` — used by Xcode Previews and UI tests. In-memory DB, no network.
@MainActor
struct AppDependencyContainer {
    let appearance = AppAppearance()
    let cardPricingProvider: (any CardPricingProvider)?
    let cardRepository: CardRepository
    let cardSetRepository: CardSetRepository
    let cardOwnershipRepository: CardOwnershipRepository
    let deckRepository: DeckRepository
    let tournamentRepository: TournamentRepository = LimitlessTournamentRepository()
    let decklistURLFetcher: any DecklistURLFetcher = URLSessionDecklistFetcher()
    var competitionBackupRepository: CompetitionBackupRepository? { competitionRepository as? CompetitionBackupRepository }
    let competitionRepository: (any MatchRecordRepository & MatchupMatrixRepository)?
    var deckNoteRepository: DeckNoteRepository? { deckRepository as? any DeckNoteRepository }
    var deckVariantRepository: DeckVariantRepository? { competitionRepository as? DeckVariantRepository }
    var cardPricingRepository: CardPricingRepository { database.cardPricingRepository }
    /// Opt-in iCloud sync. Constructing the engine touches nothing: the
    /// CloudKit provider is only queried after the user enables the toggle
    /// in Settings, so builds without the entitlement/account run normally.
    let userDataSyncEngine: any UserDataSyncEngine
    let expansionMetadataCacheStore: ExpansionMetadataCacheStore?
    let expansionViewPreferencesStore: ExpansionViewPreferencesStore
    let syncStateRepository: SyncStateRepository
    let userProfileRepository: any UserProfileRepository
    /// User-imported ban list (Settings); empty until the user imports one.
    let banListRepository: any BanListRepository = UserDefaultsBanListRepository()
    /// Price watchlist thresholds (local store; prices only from the
    /// existing TCGDex/Cardmarket cache, notifications opt-in).
    let priceWatchRepository: any PriceWatchRepository = UserDefaultsPriceWatchRepository()
    /// AI coaching (v0.6) bring-your-own-key: preferences in UserDefaults,
    /// the user's key only in the Keychain, Gemini provider over HTTPS.
    /// Building this touches neither Keychain nor network; both wait for
    /// the user's opt-in in Settings and per-request payload consent.
    let aiCoachingPreferencesRepository: any AICoachingPreferencesRepository =
        UserDefaultsAICoachingPreferencesRepository()
    let aiCoachingKeyStore: any APIKeyStoring = KeychainAPIKeyStore()
    let aiCoachingProvider: any AICoachingProvider = GeminiCoachingProvider()
    /// CardTrader BYOK: preferences in UserDefaults, the user's JWT
    /// only in the Keychain, API client with on-device quote cache.
    /// Building this touches neither Keychain nor network; both wait
    /// for the user's opt-in in Settings.
    let cardTraderPreferencesRepository: any CardTraderPreferencesRepository =
        UserDefaultsCardTraderPreferences()
    let cardTraderTokenStore: any CardTraderTokenStoring =
        KeychainCardTraderTokenStore()
    let cardTraderMappingStore: any CardTraderMappingStoring =
        UserDefaultsCardTraderMappingStore()
    let cardTraderQuoteCache: any CardTraderQuoteCaching
    let cardTraderProvider: any CardTraderProvider
    /// Marketplace visibility (CardTrader primary, Cardmarket):
    /// both enabled by default, persisted in UserDefaults, shared
    /// as one observable store so Settings and card detail agree.
    let marketplacePreferencesRepository: any MarketplacePreferencesRepository
    let marketplacePreferencesStore: MarketplacePreferencesStore
    /// PokéAPI species enrichment for the Pokédex detail: free, no key,
    /// on demand per opened species, responses cached persistently on
    /// device. Building this touches no network.
    let pokedexEnrichmentRepository: any PokedexEnrichmentRepository

    var cardTraderWorkspace: CardTraderWorkspace {
        CardTraderWorkspace(
            preferencesRepository: cardTraderPreferencesRepository,
            tokenStore: cardTraderTokenStore,
            provider: cardTraderProvider,
            mappingStore: cardTraderMappingStore,
            quoteCache: cardTraderQuoteCache,
            logger: logger,
            identityProvider: cardPricingProvider as? any CardTraderIdentityProviding
        )
    }
    /// Personal league/tournament calendar: local store + opt-in local
    /// reminders. Constructing the service asks for no permission.
    let personalEventRepository: PersonalEventRepository = UserDefaultsPersonalEventRepository()
    /// v1.1 deep collection archive (locations/ledger/price history/
    /// sweep sessions). Nil if the file archive cannot be created:
    /// the feature hides rather than pretending to persist. Included
    /// in backup export; not in iCloud sync yet (ownership syncs).
    let deepCollectionRepository: (any DeepCollectionRepository)?
    /// League day (v1.3): tournament sessions, manual Championship
    /// Points and card loans in one local, offline store.
    let leagueDayRepository: LeagueDayRepository = UserDefaultsLeagueDayRepository()
    let personalEventReminderScheduler: any EventReminderScheduler =
        PersonalEventNotificationService()
    let logger: AppLogger
    /// The single disk-backed image pipeline; `nil` in `.bundled`
    /// (previews/UI tests) or if the caches directory cannot be
    /// resolved. Bulk work (prefetch, Offline, Settings accounting)
    /// is skipped then; display falls back to
    /// `imagePipelineForDisplay`.
    let imagePipeline: ImagePipeline?

    /// What `CachedAsyncImage` loads through: the disk-backed
    /// pipeline when there is one, otherwise the transient no-cache
    /// pipeline so previews still render real artwork.
    var imagePipelineForDisplay: any PTLImagePipeline {
        if let imagePipeline {
            return imagePipeline
        }
        return PTLTransientImagePipeline()
    }

    let database: AppDatabase
    let cardDataSource: CardDataSource

    init(environment: AppEnvironment = .bundled, preparedDatabase: PreparedDatabase? = nil) {
        let logger = ConsoleAppLogger()
        self.logger = logger
        let quoteCache = UserDefaultsCardTraderQuoteCache()
        cardTraderQuoteCache = quoteCache
        cardTraderProvider = CardTraderClient(
            quoteCache: quoteCache, logger: logger
        )
        let marketplacePreferencesRepository =
            UserDefaultsMarketplacePreferencesRepository()
        self.marketplacePreferencesRepository = marketplacePreferencesRepository
        marketplacePreferencesStore = MarketplacePreferencesStore(
            repository: marketplacePreferencesRepository
        )
        let pokeAPICache: any PokeAPIResponseCaching
        if let fileCache = try? FilePokeAPIResponseCache() {
            pokeAPICache = fileCache
        } else {
            logger.warning("FilePokeAPIResponseCache init failed; PokéAPI enrichment will not be cached")
            pokeAPICache = InMemoryPokeAPIResponseCache()
        }
        pokedexEnrichmentRepository = PokeAPIClient(cache: pokeAPICache, logger: logger)

        // Infra: caches + preferences (app-owned, not in packages)
        expansionMetadataCacheStore = (try? FileExpansionMetadataCacheStore())
        if expansionMetadataCacheStore == nil {
            logger.warning("FileExpansionMetadataCacheStore init failed; metadata will not be cached")
        }
        expansionViewPreferencesStore = ExpansionViewPrefsStore()
        syncStateRepository = UserDefaultsSyncStateRepository()
        userProfileRepository = UserDefaultsUserProfileRepository()
        deepCollectionRepository = try? FileDeepCollectionRepository()
        if deepCollectionRepository == nil {
            logger.warning("FileDeepCollectionRepository unavailable; deep collection hidden")
        }
        let fileDeckRepository = try? FileDeckRepository()
        deckRepository = fileDeckRepository.map { $0 as DeckRepository }
            ?? AppDependencyContainer.makeFallbackDeckRepository(logger: logger)
        // The in-memory deck fallback is volatile: for iCloud sync it
        // counts as unavailable, so its empty contents can never
        // tombstone the cloud decks or claim state for records it
        // cannot persist.
        let deckSyncAvailable = fileDeckRepository != nil

        do {
            competitionRepository = try FileMatchRepository()
        } catch {
            logger.error("Could not open competition archive: \(error)")
            competitionRepository = nil
        }

        // Database + repositories — both environments use the Data package.
        // In-memory in `.bundled` keeps SwiftUI previews snappy and isolated.
        let cachesURL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
        // One download gate for sync details and image downloads: the
        // per-subsystem sliding windows (prefetch 4, offline 6,
        // branding 2, sync 6, visible cells) must not sum.
        let downloadGate = DownloadConcurrencyGate()
        // Ownership only syncs from the real on-disk database: an
        // in-memory fallback or a quarantined-and-recreated database
        // is empty by construction, and syncing that emptiness would
        // tombstone the cloud ownership records.
        let ownershipSyncAvailable: Bool
        switch environment {
        case .bundled:
            database = AppDependencyContainer.makeBundledDatabase(logger: logger)
            ownershipSyncAvailable = false
            imagePipeline = nil
            cardDataSource = TCGDexCardDataSource(gate: downloadGate, logger: logger)

        case .remoteCached:
            let prepared = preparedDatabase ?? Self.openProductionDatabase(logger: logger)
            database = prepared.database
            ownershipSyncAvailable = prepared.ownershipSyncAvailable
            if let imageDir = cachesURL?.appendingPathComponent("ImageCache", isDirectory: true) {
                imagePipeline = ImagePipeline(directory: imageDir, gate: downloadGate)
            } else {
                imagePipeline = nil
                logger.warning("ImagePipeline: cannot resolve caches directory")
            }
            cardDataSource = TCGDexCardDataSource(gate: downloadGate, logger: logger)
        }
        cardPricingProvider = environment == .remoteCached
            ? TCGDexCardPricingProvider(repository: database.cardPricingRepository) : nil
        cardRepository = database.cardRepository
        cardSetRepository = database.cardSetRepository
        cardOwnershipRepository = database.cardOwnershipRepository
        userDataSyncEngine = UserDataSyncEngineImpl(
            provider: CloudKitUserDataSyncProvider(),
            repositories: UserDataSyncRepositories(
                deck: deckSyncAvailable ? deckRepository : nil,
                deckNote: deckSyncAvailable ? deckRepository as? any DeckNoteRepository : nil,
                ownership: ownershipSyncAvailable ? database.cardOwnershipRepository : nil,
                match: competitionRepository,
                matchup: competitionRepository,
                variant: competitionRepository as? DeckVariantRepository,
                profile: userProfileRepository
            ),
            stateStore: UserDefaultsUserDataSyncStateStore(),
            logger: logger, ownershipCatalog: ownershipSyncAvailable ? database : nil
        )
    }

    struct PreparedDatabase: Sendable {
        let database: AppDatabase
        let ownershipSyncAvailable: Bool
    }

    nonisolated static func prepareProductionDatabase() async -> PreparedDatabase {
        let interval = PerformanceSignpost.begin("Startup.Database")
        defer { PerformanceSignpost.end("Startup.Database", interval) }
        let logger = ConsoleAppLogger()
        let prepared = openProductionDatabase(logger: logger)
        // Bundle validation and insertion run on the database writer, before
        // the container exposes repositories or sync can concurrently write.
        // The catalog revision checkpoint commits atomically with additive public rows.
        do {
            let seed = try await CatalogSnapshotSeeder.refreshBundledIfNeeded(in: prepared.database)
            if case let .merged(revision, series, sets, cards, quarantined) = seed {
                logger.info("Local catalog baseline revision=\(revision) added series=\(series) sets=\(sets) cards=\(cards) quarantine=\(quarantined); live sync remains enabled")
            }
        } catch {
            // No partially merged tables survive a failed transaction; the
            // existing provider sync path remains the fallback.
            logger.warning("Cannot seed local catalog; proceeding with provider sync: \(error)")
        }
        return prepared
    }

    private nonisolated static func openProductionDatabase(logger: AppLogger) -> PreparedDatabase {
        let dbURL: URL
        do {
            let appSupport = try FileManager.default.url(
                for: .applicationSupportDirectory, in: .userDomainMask,
                appropriateFor: nil, create: true
            )
            let directory = appSupport.appendingPathComponent("PokeTrainerLab", isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            dbURL = directory.appendingPathComponent("poketrainerlab.sqlite")
        } catch {
            // Degrade to a temporary database instead of crashing
            // at launch; the real file is retried next launch.
            logger.error("Cannot resolve application support dir, using temporary database: \(error)")
            dbURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("PokeTrainerLab", isDirectory: true)
                .appendingPathComponent("poketrainerlab.sqlite")
        }
        do {
            // `onDisk` quarantines provably corrupt files and
            // recreates the database instead of throwing; a
            // readable database that fails for another reason
            // throws with the file left exactly as found.
            let database = try AppDatabase.onDisk(at: dbURL)
            if let recovery = database.recovery {
                logger.warning(
                    "AppDatabase recovered from corruption; quarantined "
                        + "\(recovery.quarantinedFiles.map(\.path).joined(separator: ", ")); "
                        + "ownership sync unavailable this launch"
                )
            }
            return PreparedDatabase(database: database, ownershipSyncAvailable: database.recovery == nil)
        } catch {
            logger.error(
                "Cannot create AppDatabase at \(dbURL.path), "
                    + "falling back to in-memory (ownership sync unavailable): \(error)"
            )
            return PreparedDatabase(
                database: makeBundledDatabase(logger: logger), ownershipSyncAvailable: false
            )
        }
    }

    /// In-memory database for previews and as the last-resort
    /// fallback when the on-disk database cannot open. If even the
    /// in-memory store fails, a throwaway on-disk database in the
    /// temporary directory is tried before giving up: the container
    /// has no honest way to exist without a database, so only the
    /// failure of every store is a precondition failure.
    private nonisolated static func makeBundledDatabase(logger: AppLogger) -> AppDatabase {
        do {
            return try AppDatabase.inMemory()
        } catch {
            logger.error("Cannot create in-memory AppDatabase, trying temporary on-disk: \(error)")
        }
        do {
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("PokeTrainerLab", isDirectory: true)
                .appendingPathComponent("poketrainerlab-fallback.sqlite")
            return try AppDatabase.onDisk(at: url)
        } catch {
            preconditionFailure("Cannot create any AppDatabase: \(error)")
        }
    }

    private static func makeFallbackDeckRepository(logger: AppLogger) -> DeckRepository {
        logger.warning("FileDeckRepository unavailable; in-memory fallback (decks lost on app close)")
        return InMemoryFallbackDeckRepository()
    }

    func makeCollectionImportRepository() -> any CollectionImportRepository {
        GRDBCollectionImportRepository(
            database: database, syncOrchestrator: makeSyncOrchestrator(),
            deepCollectionRepository: deepCollectionRepository, logger: logger
        )
    }

    // MARK: - Use-case factories

    func makeCardSyncService() -> any CardSyncService {
        CardSyncServiceAdapter(orchestrator: makeSyncOrchestrator())
    }

    func makeHomeDashboardDataProvider() -> any HomeDashboardDataProviding {
        HomeDashboardDataAdapter(database: database)
    }

    func makeCollectionImportFileLoader() -> any CollectionImportFileLoading {
        CollectionImportFileLoaderAdapter()
    }

    func makeSyncOrchestrator() -> SyncOrchestrator {
        SyncOrchestrator(dataSource: cardDataSource, database: database, logger: logger)
    }

    func makePreloadExpansionMetadataUseCase() -> PreloadExpansionMetadataUseCase {
        PreloadExpansionMetadataUseCase(
            cardRepository: cardRepository,
            resolveExpansionMetadataUseCase: makeResolveExpansionMetadataUseCase(),
            logger: logger
        )
    }

    func makeResolveExpansionMetadataUseCase() -> ResolveExpansionMetadataUseCase {
        ResolveExpansionMetadataUseCase(cacheStore: expansionMetadataCacheStore)
    }

    func makeImagePrefetchUseCase() -> ImagePrefetchUseCase? {
        guard let imagePipeline else { return nil }
        return ImagePrefetchUseCase(cardRepository: cardRepository, pipeline: imagePipeline, logger: logger)
    }

    /// Wipes every row in the local database (catalog + cards + ownership).
    /// Used by Settings → "Reset database" before triggering a fresh sync.
    func eraseDatabase() async throws {
        if let engine = userDataSyncEngine as? UserDataSyncEngineImpl {
            try await engine.prepareForLocalOwnershipReset()
        }
        try await database.eraseAllRows()
    }
}

/// Last-resort fallback when the file-backed deck repository can't initialise.
/// Same semantics as the deleted `InMemoryDeckRepository` — kept inline so the
/// app doesn't need a separate file just for the fallback path.
private actor InMemoryFallbackDeckRepository: DeckRepository {
    private var decks: [Deck.ID: Deck] = [:]
    func decks() async throws -> [Deck] {
        decks.values.sorted { $0.name < $1.name }
    }

    func deck(id: Deck.ID) async throws -> Deck? {
        decks[id]
    }

    func save(_ deck: Deck) async throws {
        decks[deck.id] = deck
    }

    func delete(id: Deck.ID) async throws {
        decks.removeValue(forKey: id)
    }
}
