import Foundation
import PokeTrainerLabData
import PokeTrainerLabDomain

/// Replay comparison candidates through the production read path and Domain use
/// case. The bundled snapshot is seeded into an isolated in-memory database.
/// No Dex data enters the database or affects reprint decisions.
struct AuditReprintsCommand {
    struct Input: Decodable {
        let catalogRevision: String
        let reprintReview: [Candidate]
        struct Candidate: Decodable {
            let ptl: [String]
            let status: String
        }
    }

    struct Outcome: Encodable {
        let pair: [String]
        let witness: String
        let result: String
    }

    struct Report: Encodable {
        let catalogRevision: String
        let counts: [String: [String: Int]]
        let outcomes: [Outcome]
    }

    static func sourceKey(_ card: PokemonCard) -> String? {
        let language = card.language.identifier
        guard let separator = card.id.range(of: "_" + language) else { return nil }
        return language + "|" + String(card.id[..<separator.lowerBound])
    }

    func run(inputPath: String, outputPath: String) async throws -> CLIExitCode {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let input = try decoder.decode(Input.self, from: Data(contentsOf: URL(fileURLWithPath: inputPath)))
        guard input.catalogRevision == (try CatalogSnapshotReader.bundledRevision()) else {
            throw CLIUsageError("Audit and bundled catalog revisions differ. Regenerate the input audit.")
        }
        let db = try AppDatabase.inMemory()
        let reader = try CatalogSnapshotReader.bundled()
        _ = try await reader.seedIfEmpty(in: db)
        let repository = db.cardRepository
        let cards = try await repository.cards()
        let groups = Dictionary(grouping: cards.compactMap { card in
            Self.sourceKey(card).map { (key: $0, card: card) }
        }, by: \.key).mapValues { $0.map(\.card) }
        var counts: [String: [String: Int]] = [:]
        var outcomes: [Outcome] = []
        var cache: [String: Set<String>] = [:]
        let useCase = FindCatalogPrintingsUseCase()

        func linked(from source: String, to target: String) async throws -> Bool? {
            guard let variants = groups[source], !variants.isEmpty, groups[target] != nil else { return nil }
            if let cached = cache[source] { return cached.contains(target) }
            // Union across existing finishes. A distinct finish is never treated
            // as a separate gameplay card in the source-level audit.
            var result: Set<String> = []
            for card in variants {
                let found = try await useCase.execute(for: card, in: repository)
                result.formUnion(found.compactMap(Self.sourceKey))
            }
            cache[source] = result
            return result.contains(target)
        }

        for candidate in input.reprintReview {
            guard candidate.ptl.count == 2, candidate.ptl[0] != candidate.ptl[1] else { continue }
            let left = try await linked(from: candidate.ptl[0], to: candidate.ptl[1])
            let right = try await linked(from: candidate.ptl[1], to: candidate.ptl[0])
            let result: String
            switch (left, right) {
            case (.some(true), .some(true)): result = "linkedBothDirections"
            case (.some(false), .some(false)): result = "notLinked"
            case (.some, .some): result = "asymmetric"
            default: result = "missingEndpoint"
            }
            counts[candidate.status, default: [:]][result, default: 0] += 1
            outcomes.append(.init(pair: candidate.ptl, witness: candidate.status, result: result))
        }
        let report = Report(catalogRevision: input.catalogRevision, counts: counts, outcomes: outcomes)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(report).write(to: URL(fileURLWithPath: outputPath), options: .atomic)
        print(String(decoding: try encoder.encode(counts), as: UTF8.self))
        return .success
    }
}
