import Foundation
import GRDB
import PokeTrainerLabDomain

public actor GRDBCollectionImportRepository: CollectionImportRepository {
    private let database: AppDatabase
    private let syncOrchestrator: SyncOrchestrator?
    private let logger: AppLogger?

    public init(database: AppDatabase, syncOrchestrator: SyncOrchestrator? = nil, logger: AppLogger? = nil) {
        self.database = database
        self.syncOrchestrator = syncOrchestrator
        self.logger = logger
    }

    public func prepare(_ parsed: ParsedCollectionImport, internationalLanguage: CardLanguage) async throws -> CollectionImportPlan {
        let resolver = ResolveCollectionImportUseCase()
        var cards = try await database.cardRepository.cards()
        let initial = resolver.execute(parsed, cards: cards, internationalLanguage: internationalLanguage)
        let missingLines = Set(initial.issues.filter { $0.reason == .cardNotFound }.map(\.line))
        struct MissingSet: Hashable { let code: String
            let language: CardLanguage
        }
        let missingSets = Set(parsed.rows.compactMap { row -> MissingSet? in
            guard missingLines.contains(row.line), let code = resolver.setCode(for: row),
                  let language = resolver.language(for: row.locale, internationalLanguage: internationalLanguage) else { return nil }
            return MissingSet(code: code, language: language)
        })
        if let syncOrchestrator, !missingSets.isEmpty {
            // Ensure imported languages/sets are also visible in the collection browser.
            for language in Set(missingSets.map(\.language)).sorted() {
                let catalog = try await database.cardSetRepository.sets(language: language)
                let codes = Set(catalog.map(\.code))
                if missingSets.contains(where: { $0.language == language && !codes.contains($0.code) }) {
                    try Task.checkCancellation()
                    let result = await syncOrchestrator.syncMetadata(languages: [language])
                    if result.hasFailures {
                        logger?.warning("CSV import: incomplete metadata for \(language)")
                    }
                }
            }
            // Only expansions with owned cards in this import are requested.
            for set in missingSets.sorted { ($0.code, $0.language.identifier) < ($1.code, $1.language.identifier) } {
                try Task.checkCancellation()
                let result = await syncOrchestrator.syncCards(setCode: set.code, language: set.language)
                if result.hasFailures {
                    logger?.warning("CSV import: catalog unavailable for \(set.code), \(set.language)")
                }
            }
            cards = try await database.cardRepository.cards()
        }
        try Task.checkCancellation()
        return resolver.execute(parsed, cards: cards, internationalLanguage: internationalLanguage)
    }

    public func apply(_ plan: CollectionImportPlan) async throws {
        try Task.checkCancellation()
        try await database.dbWriter.write { db in
            for card in plan.cards {
                try RecordMappers.record(from: card).upsert(db)
            }
            let now = Date()
            for imported in plan.ownerships {
                let current = try CardOwnershipRecord.fetchOne(db, key: imported.variantID)
                let copiesCount = max(current?.copiesCount ?? 0, imported.copiesCount)
                // Stamp `updated_at` only on a real change, so re-importing
                // the same CSV does not make every row look freshly edited
                // to iCloud sync conflict resolution.
                let updatedAt = copiesCount == current?.copiesCount
                    ? (current?.updatedAt ?? now)
                    : now
                try CardOwnershipRecord(
                    variantID: imported.variantID, copiesCount: copiesCount, updatedAt: updatedAt
                ).upsert(db)
            }
        }
    }
}

public struct CollectionCSVFileLoader: Sendable {
    public init() {}

    public func load(_ url: URL) throws -> ParsedCollectionImport {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let limit = 20 * 1024 * 1024
        let data = try handle.read(upToCount: limit + 1) ?? Data()
        guard data.count <= limit else { throw CollectionImportError.fileTooLarge }
        let encoding: String.Encoding = if data.starts(with: [0xFF, 0xFE]) {
            .utf16LittleEndian
        } else if data.starts(with: [0xFE, 0xFF]) {
            .utf16BigEndian
        } else {
            .utf8
        }
        guard let text = String(data: data, encoding: encoding) else { throw CollectionImportError.invalidEncoding }
        return try ParseCollectionCSVUseCase().execute(text)
    }
}
