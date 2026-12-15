import Foundation
import PokeTrainerLabDomain

/// Pulls data from a `CardDataSource` and persists it via the Data package's
/// concrete repositories (which satisfy Domain protocols).
///
/// The orchestrator exposes three increasingly-heavy entry points:
/// - `syncMetadata(languages:)` — series + sets only. ~tens of HTTP requests.
///   This is the right call for InitialSync: gets the user past the launch
///   screen quickly so they can browse the catalogue.
/// - `syncCards(setCode:language:)` — cards for ONE set in ONE language.
///   Called on-demand when the user opens an expansion that has no cards yet.
/// - `syncCatalog(languages:)` — full sync (metadata + every card in every set).
///   Tens of thousands of requests for TCGDex; reserve for explicit pre-download
///   workflows. Does NOT run by default.
///
/// Concurrency: actor — multiple callers run serialised. Per-language failures
/// are isolated, so a broken Italian fetch doesn't abort the English pass.
public actor SyncOrchestrator {
    private let dataSource: CardDataSource
    private let seriesRepository: GRDBSeriesRepository
    private let cardSetRepository: GRDBCardSetRepository
    private let cardRepository: GRDBCardRepository
    private let cardPricingRepository: GRDBCardPricingRepository
    private let deltaStrategy: SyncDeltaStrategy

    public init(
        dataSource: CardDataSource,
        database: AppDatabase,
        deltaStrategy: SyncDeltaStrategy = HashEqualityDeltaStrategy()
    ) {
        self.dataSource = dataSource
        seriesRepository = database.seriesRepository
        cardSetRepository = GRDBCardSetRepository(database: database)
        cardRepository = GRDBCardRepository(database: database)
        cardPricingRepository = GRDBCardPricingRepository(database: database)
        self.deltaStrategy = deltaStrategy
    }

    // MARK: - Metadata-only sync (default for InitialSync)

    /// Series + sets, no cards. Cheap — completes in seconds.
    public func syncMetadata(languages: [CardLanguage]) async -> SyncResult {
        var failures: [SyncFailure] = []
        var seriesUpserted = 0
        var seriesSkipped = 0
        var setsUpserted = 0
        var setsSkipped = 0

        for language in languages {
            // Series
            do {
                let remote = try await dataSource.fetchSeries(language: language)
                let existingByID = await Dictionary(
                    uniqueKeysWithValues: ((try? seriesRepository.all()) ?? []).map { ($0.id, $0) }
                )
                var toWrite: [Series] = []
                for candidate in remote {
                    if deltaStrategy.shouldUpsertSeries(candidate, existing: existingByID[candidate.id]) {
                        toWrite.append(candidate)
                    } else {
                        seriesSkipped += 1
                    }
                }
                if !toWrite.isEmpty {
                    try await seriesRepository.upsert(toWrite)
                    seriesUpserted += toWrite.count
                }
            } catch {
                failures.append(SyncFailure(
                    stage: .series, language: language, setCode: nil,
                    message: String(describing: error)
                ))
                continue
            }

            // Sets
            let remoteSets: [CardSet]
            do {
                remoteSets = try await dataSource.fetchSets(language: language)
            } catch {
                failures.append(SyncFailure(
                    stage: .sets, language: language, setCode: nil,
                    message: String(describing: error)
                ))
                continue
            }
            let existingSetsByCode = await Dictionary(
                uniqueKeysWithValues: ((try? cardSetRepository.sets(language: language)) ?? [])
                    .map { ($0.code, $0) }
            )
            var setsToWrite: [CardSet] = []
            for candidate in remoteSets {
                if deltaStrategy.shouldUpsertSet(candidate, existing: existingSetsByCode[candidate.code]) {
                    setsToWrite.append(candidate)
                } else {
                    setsSkipped += 1
                }
            }
            if !setsToWrite.isEmpty {
                do {
                    try await cardSetRepository.upsert(setsToWrite)
                    setsUpserted += setsToWrite.count
                } catch {
                    failures.append(SyncFailure(
                        stage: .sets, language: language, setCode: nil,
                        message: String(describing: error)
                    ))
                }
            }
        }

        return SyncResult(
            provider: dataSource.providerID,
            languages: languages,
            seriesUpserted: seriesUpserted,
            seriesSkipped: seriesSkipped,
            setsUpserted: setsUpserted,
            setsSkipped: setsSkipped,
            failures: failures
        )
    }

    // MARK: - On-demand single-set card sync

    /// Cards for ONE set in ONE language. Call this when the user opens an
    /// expansion that has no cards persisted yet.
    public func syncCards(
        setCode: String, language: CardLanguage,
        onProgress: (@Sendable (Int, Int) -> Void)? = nil
    ) async -> SyncResult {
        var failures: [SyncFailure] = []
        var upserted = 0
        var skipped = 0
        do {
            try Task.checkCancellation()
            let cards: [PokemonCard] = if let source = dataSource as? CardDataSourceDownloadProgressReporting {
                try await source.fetchCards(setCode: setCode, language: language, onProgress: onProgress)
            } else {
                try await dataSource.fetchCards(setCode: setCode, language: language)
            }
            try Task.checkCancellation()
            let catalog = try? await cardSetRepository.sets(language: language)
            let existing: [PokemonCard] = if let set = catalog?.first(where: { $0.code == setCode }) {
                await (try? cardRepository.cards(set: set)) ?? []
            } else {
                []
            }
            let existingByID = Dictionary(uniqueKeysWithValues: existing.map { ($0.id, $0) })
            var toWrite: [PokemonCard] = []
            for candidate in cards {
                if deltaStrategy.shouldUpsertCard(candidate, existing: existingByID[candidate.id]) {
                    toWrite.append(candidate)
                } else {
                    skipped += 1
                }
            }
            if !toWrite.isEmpty {
                try await cardRepository.upsert(toWrite)
                upserted = toWrite.count
            }
            try Task.checkCancellation()
            await syncPricingIfAvailable(setCode: setCode, language: language)
        } catch {
            failures.append(SyncFailure(
                stage: .cards, language: language, setCode: setCode,
                message: String(describing: error)
            ))
        }
        return SyncResult(
            provider: dataSource.providerID,
            languages: [language],
            cardsUpserted: upserted,
            cardsSkipped: skipped,
            failures: failures
        )
    }

    private func syncPricingIfAvailable(setCode: String, language: CardLanguage) async {
        guard let pricingDataSource = dataSource as? CardPricingDataSource, let pricing = try? await pricingDataSource.fetchPricing(
            setCode: setCode,
            language: language
        ), !pricing.isEmpty else { return }
        try? await cardPricingRepository.save(pricing)
    }

    // MARK: - Full sync (rarely used)

    /// Metadata + every card in every set, across every requested language.
    /// **Tens of thousands of HTTP requests** for TCGDex's full catalogue.
    /// Reserve for explicit pre-download flows; do NOT call this from
    /// startup-blocking screens.
    public func syncCatalog(languages: [CardLanguage]) async -> SyncResult {
        let metadataResult = await syncMetadata(languages: languages)
        if metadataResult.hasFailures {
            return metadataResult
        }

        var failures = metadataResult.failures
        var cardsUpserted = 0
        var cardsSkipped = 0
        for language in languages {
            let sets = await (try? cardSetRepository.sets(language: language)) ?? []
            for set in sets {
                let result = await syncCards(setCode: set.code, language: language)
                cardsUpserted += result.cardsUpserted
                cardsSkipped += result.cardsSkipped
                failures.append(contentsOf: result.failures)
            }
        }
        return SyncResult(
            provider: dataSource.providerID,
            languages: languages,
            seriesUpserted: metadataResult.seriesUpserted,
            seriesSkipped: metadataResult.seriesSkipped,
            setsUpserted: metadataResult.setsUpserted,
            setsSkipped: metadataResult.setsSkipped,
            cardsUpserted: cardsUpserted,
            cardsSkipped: cardsSkipped,
            failures: failures
        )
    }
}
