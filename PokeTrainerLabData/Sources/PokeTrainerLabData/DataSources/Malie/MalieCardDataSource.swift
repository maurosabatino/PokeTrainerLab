import Foundation
import PokeTrainerLabDomain

/// `CardDataSource` backed by Malie static-JSON CDN. The Malie API publishes
/// versioned JSON files at known paths — caller passes the base URL + index
/// path at init.
///
/// Single-language by design (same as `TCGDexCardDataSource`). For each
/// requested language, English is also fetched to populate canonical identity
/// fields, then the two payloads are zipped at the mapper.
public actor MalieCardDataSource: CardDataSource {
    public let providerID: CardSourceProvider = .malie

    private let httpClient: HTTPDataClient
    private let baseURL: URL
    private let indexPath: String
    private let decoder: JSONDecoder

    public init(
        baseURL: URL,
        indexPath: String = "index.json",
        httpClient: HTTPDataClient = URLSessionHTTPDataClient()
    ) {
        self.baseURL = baseURL
        self.indexPath = indexPath
        self.httpClient = httpClient
        self.decoder = JSONDecoder()
    }

    public func fetchSeries(language: CardLanguage) async throws -> [Series] {
        let index = try await loadIndex()
        return MalieMapper.mapSeries(from: index)
    }

    public func fetchSets(language: CardLanguage) async throws -> [CardSet] {
        let index = try await loadIndex()
        return MalieMapper.mapSets(from: index, language: language)
    }

    public func fetchCards(setCode: String, language: CardLanguage) async throws -> [PokemonCard] {
        let index = try await loadIndex()

        // English is canonical and must be available — competitive identity
        // depends on it. Fail loudly when English is missing.
        guard let englishCards = try await loadSetCards(
            setCode: setCode, language: .english, in: index
        ) else {
            throw CardDataSourceError.setNotFound(setCode: setCode)
        }

        // Localised payload is optional: when missing the English copy is
        // returned as-is, ensuring the user at least sees something.
        let localizedCards: [MalieCardDTO]
        if language == .english {
            localizedCards = englishCards
        } else if let payload = try await loadSetCards(setCode: setCode, language: language, in: index) {
            localizedCards = payload
        } else {
            localizedCards = englishCards
        }

        // The Malie index entry for the language carries the abbreviation we want
        // to attach to every card. Falls back to upper-cased set code.
        let abbreviation = abbreviation(for: setCode, in: index, language: language)
            ?? setCode.uppercased()

        return MalieMapper.mapCards(
            englishCards: englishCards,
            localizedCards: localizedCards,
            language: language,
            setCode: setCode,
            setAbbreviation: abbreviation
        )
    }

    // MARK: - Private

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

    private func loadSetCards(
        setCode: String,
        language: CardLanguage,
        in index: MalieSetIndexDTO
    ) async throws -> [MalieCardDTO]? {
        guard let entry = entry(for: setCode, in: index, language: language),
              let path = entry.path?.nonEmptyOrNil,
              let url = URL(string: path, relativeTo: baseURL)?.absoluteURL
        else { return nil }
        let data: Data
        do {
            data = try await httpClient.data(from: url)
        } catch {
            return nil
        }
        do {
            return try decoder.decode([MalieCardDTO].self, from: data)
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
