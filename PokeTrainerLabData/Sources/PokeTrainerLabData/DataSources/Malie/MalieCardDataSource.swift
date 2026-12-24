import Foundation
import PokeTrainerLabDomain

/// `CardDataSource` backed by Malie static-JSON CDN. The Malie API publishes
/// versioned JSON files at known paths — caller passes the base URL + index
/// path at init.
///
/// Single-language by design (same as `TCGDexCardDataSource`). For each
/// requested language, English is also fetched to populate canonical identity
/// fields, then the two payloads are zipped at the mapper.
///
/// A missing/failed localised payload falls back to English but is reported
/// in the outcome coverage (best-effort when genuinely absent, required when
/// the fetch failed) instead of being silently absorbed.
public actor MalieCardDataSource: CardDataSource {
    public let providerID: CardSourceProvider = .malie

    private let httpClient: HTTPDataClient
    private let baseURL: URL
    private let indexPath: String
    private let decoder: JSONDecoder
    private let logger: AppLogger?

    public init(
        baseURL: URL,
        indexPath: String = "index.json",
        httpClient: HTTPDataClient = URLSessionHTTPDataClient(),
        logger: AppLogger? = nil
    ) {
        self.baseURL = baseURL
        self.indexPath = indexPath
        self.httpClient = httpClient
        self.logger = logger
        self.decoder = JSONDecoder()
    }

    public func fetchSeries(language: CardLanguage) async throws -> SyncFetchOutcome<[Series]> {
        let index = try await loadIndex()
        let series = MalieMapper.mapSeries(from: index)
        let coverage = SyncCoverage.complete(scope: .series, language: language, count: series.count)
        return SyncFetchOutcome(value: series, coverage: [coverage])
    }

    public func fetchSets(language: CardLanguage) async throws -> SyncFetchOutcome<[CardSet]> {
        let index = try await loadIndex()
        let sets = MalieMapper.mapSets(from: index, language: language)
        let coverage = SyncCoverage.complete(scope: .sets, language: language, count: sets.count)
        return SyncFetchOutcome(value: sets, coverage: [coverage])
    }

    public func fetchCards(
        setCode: String, language: CardLanguage
    ) async throws -> SyncFetchOutcome<[PokemonCard]> {
        let index = try await loadIndex()

        // English is canonical and must be available — competitive identity
        // depends on it. Fail loudly when English is missing or unreachable.
        let englishCards: [MalieCardDTO]
        switch try await loadSetCards(setCode: setCode, language: .english, in: index) {
        case let .payload(cards):
            englishCards = cards
        case .missing:
            throw CardDataSourceError.setNotFound(setCode: setCode)
        case let .failed(message):
            throw CardDataSourceError.transport(message: message)
        }

        let localized = try await localizedCards(LocalizedRequest(
            setCode: setCode, language: language, index: index, englishCards: englishCards
        ))
        let localizedCards = localized.cards
        var coverage = localized.coverage

        // The Malie index entry for the language carries the abbreviation we want
        // to attach to every card. Falls back to upper-cased set code.
        let abbreviation = abbreviation(for: setCode, in: index, language: language)
            ?? setCode.uppercased()

        let cards = MalieMapper.mapCards(
            englishCards: englishCards,
            localizedCards: localizedCards,
            language: language,
            setCode: setCode,
            setAbbreviation: abbreviation
        )
        let cardsCoverage = SyncCoverage(
            scope: .cards, language: language, setCode: setCode,
            expectedCount: englishCards.count,
            obtainedCount: cards.count,
            failures: cards.count >= englishCards.count ? [] : [SyncDetailFailure(
                scope: .cards, language: language, setCode: setCode, itemID: setCode,
                kind: .malformed,
                message: "Mapped \(cards.count)/\(englishCards.count) cards for \(setCode)"
            )]
        )
        coverage.insert(cardsCoverage, at: 0)
        for entry in coverage where entry.isPartial {
            logger?.warning(
                "Partial Malie sync scope=\(entry.scope.rawValue) set=\(setCode) "
                    + "language=\(language.identifier) obtained=\(entry.obtainedCount)/\(entry.expectedCount)"
            )
        }
        return SyncFetchOutcome(value: cards, coverage: coverage)
    }

    private struct LocalizedRequest {
        let setCode: String
        let language: CardLanguage
        let index: MalieSetIndexDTO
        let englishCards: [MalieCardDTO]
    }

    private struct LocalizedOutcome {
        let cards: [MalieCardDTO]
        let coverage: [SyncCoverage]
    }

    /// Localised payload is optional: when missing the English copy is
    /// returned as-is, ensuring the user at least sees something. The gap
    /// is still reported: absent translation = best-effort partial, failed
    /// fetch = required partial so the set remains retryable.
    private func localizedCards(_ request: LocalizedRequest) async throws -> LocalizedOutcome {
        let englishCards = request.englishCards
        let language = request.language
        let setCode = request.setCode
        if language == .english {
            return LocalizedOutcome(cards: englishCards, coverage: [])
        }
        switch try await loadSetCards(setCode: setCode, language: language, in: request.index) {
        case let .payload(cards):
            let coverage = SyncCoverage(
                scope: .localizedCards, language: language, setCode: setCode,
                expectedCount: englishCards.count,
                obtainedCount: min(cards.count, englishCards.count),
                failures: cards.count >= englishCards.count ? [] : [SyncDetailFailure(
                    scope: .localizedCards, language: language, setCode: setCode,
                    itemID: setCode, kind: .notFound,
                    message: "Localised payload has \(cards.count)/\(englishCards.count) cards for \(setCode)"
                )],
                requirement: .bestEffort
            )
            return LocalizedOutcome(cards: cards, coverage: [coverage])
        case .missing:
            let coverage = localizedFailureCoverage(LocalizedFailure(
                setCode: setCode, language: language, expectedCount: englishCards.count,
                kind: .notFound, requirement: .bestEffort,
                message: "No localised payload for \(setCode) in \(language.identifier)"
            ))
            return LocalizedOutcome(cards: englishCards, coverage: [coverage])
        case let .failed(message):
            let coverage = localizedFailureCoverage(LocalizedFailure(
                setCode: setCode, language: language, expectedCount: englishCards.count,
                kind: .transport, requirement: .required, message: message
            ))
            return LocalizedOutcome(cards: englishCards, coverage: [coverage])
        }
    }

    // MARK: - Private

    /// Typed input for `localizedFailureCoverage`: one named value instead
    /// of six parameters.
    private struct LocalizedFailure {
        let setCode: String
        let language: CardLanguage
        let expectedCount: Int
        let kind: SyncDetailFailure.Kind
        let requirement: SyncCoverageRequirement
        let message: String
    }

    private func localizedFailureCoverage(_ failure: LocalizedFailure) -> SyncCoverage {
        SyncCoverage(
            scope: .localizedCards, language: failure.language, setCode: failure.setCode,
            expectedCount: failure.expectedCount, obtainedCount: 0,
            failures: [SyncDetailFailure(
                scope: .localizedCards, language: failure.language, setCode: failure.setCode,
                itemID: failure.setCode, kind: failure.kind, message: failure.message
            )],
            requirement: failure.requirement
        )
    }

    private func loadIndex() async throws -> MalieSetIndexDTO {
        guard let url = URL(string: indexPath, relativeTo: baseURL)?.absoluteURL else {
            throw CardDataSourceError.invalidEndpoint(indexPath)
        }
        let data = try await httpClient.data(from: url)
        do {
            return try decoder.decode(MalieSetIndexDTO.self, from: data)
        } catch {
            throw CardDataSourceError.malformedResponse(
                detail: "malie index: \(error.localizedDescription)"
            )
        }
    }

    private enum SetCardsResult {
        case payload([MalieCardDTO])
        case missing
        case failed(message: String)
    }

    private func loadSetCards(
        setCode: String,
        language: CardLanguage,
        in index: MalieSetIndexDTO
    ) async throws -> SetCardsResult {
        guard let entry = entry(for: setCode, in: index, language: language),
              let path = entry.path?.nonEmptyOrNil,
              let url = URL(string: path, relativeTo: baseURL)?.absoluteURL
        else { return .missing }
        let data: Data
        do {
            data = try await httpClient.data(from: url)
        } catch {
            if Task.isCancelled || error is CancellationError {
                throw CancellationError()
            }
            if case let CardDataSourceError.httpStatus(code, _) = error, code == 404 {
                return .missing
            }
            return .failed(message: String(describing: error))
        }
        do {
            return .payload(try decoder.decode([MalieCardDTO].self, from: data))
        } catch {
            throw CardDataSourceError.malformedResponse(
                detail: "malie set \(setCode) lang \(language.identifier): \(error.localizedDescription)"
            )
        }
    }

    private func entry(
        for setCode: String,
        in index: MalieSetIndexDTO,
        language: CardLanguage
    ) -> MalieSetIndexEntryDTO? {
        let normalizedTarget = language.identifier
        let matchingKey = index.setsByLanguage.keys.first(where: {
            MalieMapper.normalizeLanguage($0) == normalizedTarget
        })
        guard let key = matchingKey, let entries = index.setsByLanguage[key] else { return nil }
        return entries.first { entry in
            guard let path = entry.path?.nonEmptyOrNil else { return false }
            return MalieMapper.extractSetCode(fromPath: path) == setCode
        }
    }

    private func abbreviation(
        for setCode: String,
        in index: MalieSetIndexDTO,
        language: CardLanguage
    ) -> String? {
        entry(for: setCode, in: index, language: language)?.abbr?.nonEmptyOrNil
    }
}

private extension String {
    var nonEmptyOrNil: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
