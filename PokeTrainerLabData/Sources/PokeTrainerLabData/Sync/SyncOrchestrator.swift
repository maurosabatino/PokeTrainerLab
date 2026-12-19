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
/// Partial syncs are explicit: obtained rows are persisted, but every
/// required coverage scope below `completenessThreshold` (100% by default)
/// adds an aggregated `SyncFailure`, is logged, and makes
/// `SyncResult.isComplete == false`, so no caller can checkpoint a partial
/// set as complete. Best-effort gaps (missing translations, pricing) are
/// reported via `SyncResult.coverage`/`isPartial` without blocking.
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
    private let logger: AppLogger?
    private let completenessThreshold: Double

    public init(
        dataSource: CardDataSource,
        database: AppDatabase,
        deltaStrategy: SyncDeltaStrategy = HashEqualityDeltaStrategy(),
        logger: AppLogger? = nil,
        completenessThreshold: Double = SyncCoverage.defaultCompletenessThreshold
    ) {
        self.dataSource = dataSource
        seriesRepository = database.seriesRepository
        cardSetRepository = GRDBCardSetRepository(database: database)
        cardRepository = GRDBCardRepository(database: database)
        cardPricingRepository = GRDBCardPricingRepository(database: database)
        self.deltaStrategy = deltaStrategy
        self.logger = logger
        self.completenessThreshold = min(1, max(0, completenessThreshold))
    }

    // MARK: - Metadata-only sync (default for InitialSync)

    /// Series + sets, no cards. Cheap — completes in seconds.
    public func syncMetadata(languages: [CardLanguage]) async -> SyncResult {
        let signpostState = PerformanceSignpost.begin("SyncMetadata")
        defer { PerformanceSignpost.end("SyncMetadata", signpostState) }
        var state = MetadataSyncState()
        for language in languages {
            let seriesResult = await syncSeries(language: language, state: state)
            state = seriesResult.state
            guard seriesResult.succeeded else { continue }
            state = await syncSets(language: language, state: state)
        }
        return SyncResult(
            provider: dataSource.providerID,
            languages: languages,
            seriesUpserted: state.seriesUpserted,
            seriesSkipped: state.seriesSkipped,
            setsUpserted: state.setsUpserted,
            setsSkipped: state.setsSkipped,
            failures: state.failures,
            coverage: state.coverage
        )
    }

    /// Accumulators for one `syncMetadata` run, passed as typed state
    /// instead of a pile of inout counters.
    private struct MetadataSyncState {
        var failures: [SyncFailure] = []
        var coverage: [SyncCoverage] = []
        var seriesUpserted = 0
        var seriesSkipped = 0
        var setsUpserted = 0
        var setsSkipped = 0
    }

    /// Returns false when the series pass failed, so the caller skips sets
    /// for this language (same isolation as before the extraction).
    private func syncSeries(
        language: CardLanguage,
        state: MetadataSyncState
    ) async -> (state: MetadataSyncState, succeeded: Bool) {
        var state = state
        do {
            let outcome = try await dataSource.fetchSeries(language: language)
            record(outcome.coverage, into: &state.coverage, failures: &state.failures)
            let seriesRepo = seriesRepository
            let existingSeries = await existingOrEmpty(label: "series") { try await seriesRepo.all() }
            let existingByID = Dictionary(existingSeries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            var toWrite: [Series] = []
            for candidate in outcome.value {
                if deltaStrategy.shouldUpsertSeries(candidate, existing: existingByID[candidate.id]) {
                    toWrite.append(candidate)
                } else {
                    state.seriesSkipped += 1
                }
            }
            if !toWrite.isEmpty {
                try await seriesRepository.upsert(toWrite)
                state.seriesUpserted += toWrite.count
            }
            return (state, true)
        } catch {
            state.failures.append(SyncFailure(
                stage: .series, language: language, setCode: nil,
                message: String(describing: error)
            ))
            logger?.error("Series sync failed language=\(language.identifier): \(error)")
            return (state, false)
        }
    }

    private func syncSets(language: CardLanguage, state: MetadataSyncState) async -> MetadataSyncState {
        var state = state
        let remoteSets: [CardSet]
        do {
            let outcome = try await dataSource.fetchSets(language: language)
            record(outcome.coverage, into: &state.coverage, failures: &state.failures)
            remoteSets = outcome.value
        } catch {
            state.failures.append(SyncFailure(
                stage: .sets, language: language, setCode: nil,
                message: String(describing: error)
            ))
            logger?.error("Sets sync failed language=\(language.identifier): \(error)")
            return state
        }
        let setRepo = cardSetRepository
        let existingSets = await existingOrEmpty(label: "sets") {
            try await setRepo.sets(language: language)
        }
        let existingSetsByCode = Dictionary(existingSets.map { ($0.code, $0) }, uniquingKeysWith: { first, _ in first })
        var setsToWrite: [CardSet] = []
        for candidate in remoteSets {
            if deltaStrategy.shouldUpsertSet(candidate, existing: existingSetsByCode[candidate.code]) {
                setsToWrite.append(candidate)
            } else {
                state.setsSkipped += 1
            }
        }
        guard !setsToWrite.isEmpty else { return state }
        do {
            try await cardSetRepository.upsert(setsToWrite)
            state.setsUpserted += setsToWrite.count
        } catch {
            state.failures.append(SyncFailure(
                stage: .sets, language: language, setCode: nil,
                message: String(describing: error)
            ))
            logger?.error("Sets persist failed language=\(language.identifier): \(error)")
        }
        return state
    }

    // MARK: - On-demand single-set card sync

    /// Cards for ONE set in ONE language. Call this when the user opens an
    /// expansion that has no cards persisted yet. A partial fetch persists
    /// the obtained cards but reports `isComplete == false` with an
    /// aggregated failure, so the set stays retryable.
    public func syncCards(
        setCode: String, language: CardLanguage,
        onProgress: (@Sendable (Int, Int) -> Void)? = nil
    ) async -> SyncResult {
        let signpostState = PerformanceSignpost.begin("SyncCards")
        defer { PerformanceSignpost.end("SyncCards", signpostState) }
        var failures: [SyncFailure] = []
        var coverage: [SyncCoverage] = []
        var upserted = 0
        var skipped = 0
        do {
            try Task.checkCancellation()
            let outcome: SyncFetchOutcome<[PokemonCard]> =
                if let source = dataSource as? CardDataSourceDownloadProgressReporting {
                    try await source.fetchCards(setCode: setCode, language: language, onProgress: onProgress)
                } else {
                    try await dataSource.fetchCards(setCode: setCode, language: language)
                }
            record(outcome.coverage, into: &coverage, failures: &failures)
            let cards = outcome.value
            try Task.checkCancellation()
            let cardRepo = cardRepository
            let existing = await existingOrEmpty(label: "cards") {
                try await cardRepo.cards(setCode: setCode, language: language)
            }
            let existingByID = Dictionary(existing.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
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
            if let pricingCoverage = try await syncPricingIfAvailable(setCode: setCode, language: language) {
                record([pricingCoverage], into: &coverage, failures: &failures)
            }
        } catch {
            failures.append(SyncFailure(
                stage: .cards, language: language, setCode: setCode,
                message: String(describing: error)
            ))
            logger?.error("Cards sync failed set=\(setCode) language=\(language.identifier): \(error)")
        }
        return SyncResult(
            provider: dataSource.providerID,
            languages: [language],
            cardsUpserted: upserted,
            cardsSkipped: skipped,
            failures: failures,
            coverage: coverage
        )
    }

    /// Pricing is best-effort: a failure is logged and reported as partial
    /// coverage, but never blocks treating the set's cards as complete.
    private func syncPricingIfAvailable(setCode: String, language: CardLanguage) async throws -> SyncCoverage? {
        guard let pricingDataSource = dataSource as? CardPricingDataSource else { return nil }
        do {
            let pricing = try await pricingDataSource.fetchPricing(setCode: setCode, language: language)
            if !pricing.isEmpty {
                // Incremental write: pricing snapshots for a set mostly
                // repeat between syncs; rewriting every row each time was
                // the one non-delta write left in the pipeline.
                let existing: [CardPricing]
                do {
                    existing = try await cardPricingRepository.pricing(variantIDs: pricing.map(\.variantID))
                } catch {
                    logger?.warning("Pricing delta lookup failed, rewriting set pricing: \(error)")
                    existing = []
                }
                let existingByVariant = Dictionary(existing.map { ($0.variantID, $0) }, uniquingKeysWith: { first, _ in first })
                let changed = pricing.filter { existingByVariant[$0.variantID] != $0 }
                if !changed.isEmpty {
                    try await cardPricingRepository.save(changed)
                }
            }
            return .complete(scope: .pricing, language: language, setCode: setCode, count: 1, requirement: .bestEffort)
        } catch {
            if Task.isCancelled || error is CancellationError {
                throw CancellationError()
            }
            logger?.warning("Pricing sync failed set=\(setCode) language=\(language.identifier): \(error)")
            return SyncCoverage(
                scope: .pricing, language: language, setCode: setCode,
                expectedCount: 1, obtainedCount: 0,
                failures: [SyncDetailFailure(
                    scope: .pricing, language: language, setCode: setCode, itemID: setCode,
                    kind: .transport, message: String(describing: error)
                )],
                requirement: .bestEffort
            )
        }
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
        var coverage = metadataResult.coverage
        var cardsUpserted = 0
        var cardsSkipped = 0
        for language in languages {
            let sets: [CardSet]
            do {
                sets = try await cardSetRepository.sets(language: language)
            } catch {
                failures.append(SyncFailure(
                    stage: .sets, language: language, setCode: nil,
                    message: String(describing: error)
                ))
                logger?.error("Catalog sets lookup failed language=\(language.identifier): \(error)")
                continue
            }
            for set in sets {
                let result = await syncCards(setCode: set.code, language: language)
                cardsUpserted += result.cardsUpserted
                cardsSkipped += result.cardsSkipped
                failures.append(contentsOf: result.failures)
                coverage.append(contentsOf: result.coverage)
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
            failures: failures,
            coverage: coverage
        )
    }

    /// Delta-sync lookup of already-persisted rows. A read failure is logged
    /// and treated as "nothing persisted" so everything is upserted: safe,
    /// but never silent.
    private func existingOrEmpty<Element>(
        label: String,
        load: () async throws -> [Element]
    ) async -> [Element] {
        do {
            return try await load()
        } catch {
            logger?.warning("Existing \(label) lookup failed, upserting all: \(error)")
            return []
        }
    }
}

// MARK: - Coverage recording

extension SyncOrchestrator {
    // MARK: - Coverage recording

    /// Normalises coverage to this orchestrator's threshold, deduplicates
    /// entries reported by more than one fetch (e.g. series coverage rides
    /// along with both `fetchSeries` and `fetchSets`), logs partial scopes,
    /// and turns each blocking partial into one aggregated `SyncFailure`.
    private func record(
        _ entries: [SyncCoverage],
        into coverage: inout [SyncCoverage],
        failures: inout [SyncFailure]
    ) {
        for entry in entries {
            let normalised = entry.applying(completenessThreshold: completenessThreshold)
            guard !coverage.contains(normalised) else { continue }
            coverage.append(normalised)
            guard normalised.isPartial else { continue }
            let set = normalised.setCode.map { " set=\($0)" } ?? ""
            logger?.warning(
                "Partial sync scope=\(normalised.scope.rawValue) language=\(normalised.language.identifier)\(set) "
                    + "obtained=\(normalised.obtainedCount)/\(normalised.expectedCount) "
                    + "requirement=\(normalised.requirement.rawValue) failures=\(normalised.failures.count)"
            )
            guard normalised.isBlockingPartial else { continue }
            failures.append(SyncFailure(
                stage: Self.stage(for: normalised.scope),
                language: normalised.language,
                setCode: normalised.setCode,
                message: Self.partialMessage(for: normalised)
            ))
        }
    }

    private static func stage(for scope: SyncCoverageScope) -> SyncFailure.Stage {
        switch scope {
        case .series: .series
        case .sets: .sets
        case .cards, .localizedCards, .pricing: .cards
        }
    }

    private static func partialMessage(for coverage: SyncCoverage) -> String {
        let ids = coverage.failures.prefix(20).map(\.itemID).joined(separator: ", ")
        let suffix = coverage.failures.count > 20 ? ", +\(coverage.failures.count - 20) more" : ""
        let set = coverage.setCode.map { " set=\($0)" } ?? ""
        return "Partial sync scope=\(coverage.scope.rawValue)\(set) language=\(coverage.language.identifier) "
            + "obtained=\(coverage.obtainedCount)/\(coverage.expectedCount) "
            + "threshold=\(coverage.completenessThreshold) failures=[\(ids)\(suffix)]"
    }
}
