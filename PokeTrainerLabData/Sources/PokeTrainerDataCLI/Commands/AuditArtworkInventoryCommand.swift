import Foundation
import GRDB
import PokeTrainerLabData
import PokeTrainerLabDomain

/// Diagnostic-only inventory of resolved artwork URLs, using the existing
/// Domain/Data path for physical and Pocket cards. Open the source in SQLite
/// read-only mode; copy only public catalog tables into an in-memory store.
/// No ownership, decks, prices, Keychain, settings or personal data are read.
struct AuditArtworkInventoryCommand {
    struct Card: Encodable {
        let catalog: String
        let id: String
        let language: String
        let set: String
        let number: String
        let name: String
        let visible: Bool
        let storedFront: String?
        let storedArtworkLanguage: String?
        let storedCandidates: [URL]
        let gridCandidates: [URL]
        let detailCandidates: [URL]
        let malie: CardImages?
        let live: CardImages?
        let foil: String?
    }

    struct SetAsset: Encodable {
        let catalog: String
        let language: String
        let code: String
        let name: String
        let expected: Int
        let logoURL: String?
        let symbolURL: String?
        let candidates: [URL]
    }

    struct Inventory: Encodable {
        let schemaVersion = 1
        let checkedAt: Date
        let catalogRevision: String
        let rawPhysicalCount: Int
        let visiblePhysicalCount: Int
        let cards: [Card]
        let sets: [SetAsset]
    }

    func run(databasePath: String, outputPath: String) async throws -> CLIExitCode {
        var config = Configuration()
        config.readonly = true
        let source = try DatabaseQueue(path: databasePath, configuration: config)
        let memory = try AppDatabase.inMemory()
        // Streaming row copy inside a consistent source transaction. The target
        // is private memory, not a second file on the nearly-full disk.
        try await memory.dbWriter.write { target in
            try source.read { readDB in
                for table in ["series", "card_set", "pokemon_card"] {
                    let cursor = try Row.fetchCursor(readDB, sql: "SELECT * FROM \(table)")
                    guard let first = try cursor.next() else { continue }
                    let columns = first.columnNames.map { "\"" + $0 + "\"" }.joined(separator: ", ")
                    let placeholders = Array(repeating: "?", count: first.count).joined(separator: ", ")
                    let insert = try target.makeStatement(sql: "INSERT INTO \(table) (\(columns)) VALUES (\(placeholders))")
                    try insert.execute(arguments: StatementArguments(first.map { $0.1 }))
                    while let row = try cursor.next() {
                        try insert.execute(arguments: StatementArguments(row.map { $0.1 }))
                    }
                }
            }
        }

        let rawRows: [(id: String, language: String, front: String?)] = try await memory.dbWriter.read { db in
            try Row.fetchAll(db, sql: "SELECT id, language, image_front FROM pokemon_card").map { row in
                (row["id"], row["language"], row["image_front"])
            }
        }
        let rawFronts = Dictionary(uniqueKeysWithValues: rawRows.map { row in
            ("\(row.language)|\(row.id)", row.front)
        })
        let cardIDs = Array(Set(rawRows.map(\.id))).sorted()
        let languages = try await memory.dbWriter.read { db in
            try String.fetchAll(db, sql: "SELECT DISTINCT language FROM card_set ORDER BY language")
                .map(CardLanguage.init(identifier:))
        }
        let visible = try await memory.cardRepository.cardSummaries()
        let visibleKeys = Set(visible.map { "\($0.language.identifier)|\($0.id)" })
        // Direct ID projection intentionally also includes retained hidden aliases.
        let all = try await memory.cardRepository.cardSummaries(variantIDs: cardIDs)
        guard all.count == rawRows.count else { throw CLIUsageError("Raw inventory count mismatch") }
        var cards: [Card] = []
        cards.reserveCapacity(all.count + 5000)
        for summary in all.sorted(by: { ($0.language.identifier, $0.setCode, $0.id) < ($1.language.identifier, $1.setCode, $1.id) }) {
            try Task.checkCancellation()
            let key = "\(summary.language.identifier)|\(summary.id)"
            // The production resolvers bind printing id, language, archetype and
            // finish without requesting any artwork. Preserve their actual URLs.
            let malie = await MalieFinishArtwork.images(for: summary)
            let live = await TCGLiveMaterialArtwork.images(for: summary)
            let stored = summary.images.frontCandidates
            let localized = [summary.images.front].compactMap { $0 }.filter { _ in
                summary.images.artworkLanguage == nil || summary.images.artworkLanguage == summary.language
            }
            let foreign = stored.filter { !localized.contains($0) }
            let isBall = summary.foil?.ballPattern != nil
            let grid = isBall
                ? deduplicate([malie?.front].compactMap { $0 } + stored)
                : deduplicate(localized + [malie?.front, live?.front].compactMap { $0 } + foreign)
            let detail = deduplicate([live?.front, malie?.front].compactMap { $0 } + stored)
            cards.append(Card(catalog: "physical", id: summary.id, language: summary.language.identifier,
                              set: summary.setCode, number: summary.collectorNumber.numerator, name: summary.name,
                              visible: visibleKeys.contains(key), storedFront: rawFronts[key] ?? nil,
                              storedArtworkLanguage: summary.images.artworkLanguage?.identifier,
                              storedCandidates: stored, gridCandidates: grid, detailCandidates: detail,
                              malie: malie, live: live, foil: summary.foil?.type))
            if cards.count.isMultiple(of: 1000) { print("Inventory: \(cards.count)/\(all.count) physical") }
        }
        var sets: [SetAsset] = []
        for language in languages {
            for set in try await memory.cardSetRepository.sets(language: language) {
                sets.append(SetAsset(catalog: "physical", language: language.identifier, code: set.code,
                                     name: set.name, expected: set.expectedCardCount, logoURL: set.logoURL,
                                     symbolURL: set.symbolURL, candidates: set.brandingURLCandidates))
            }
        }
        let pocket = try await BundledPocketCatalogRepository().catalog()
        for set in pocket.sets {
            sets.append(SetAsset(catalog: "pocket", language: "it-IT", code: set.code, name: set.name,
                                 expected: set.cardCount, logoURL: set.localizedLogo?.absoluteString,
                                 symbolURL: nil, candidates: deduplicate(set.logoCandidates)))
            for card in set.cards {
                let candidates = deduplicate(card.imageCandidates)
                cards.append(Card(catalog: "pocket", id: "\(set.code)-\(card.numberLabel)", language: "it-IT",
                                  set: set.code, number: card.numberLabel, name: card.name, visible: true,
                                  storedFront: card.localizedImage?.absoluteString,
                                  storedArtworkLanguage: card.localizedImage != nil ? "it-IT" : "en-US",
                                  storedCandidates: candidates, gridCandidates: candidates, detailCandidates: candidates,
                                  malie: nil, live: nil, foil: nil))
            }
        }
        let inventory = Inventory(checkedAt: Date(), catalogRevision: try CatalogSnapshotReader.bundledRevision(),
                                  rawPhysicalCount: all.count, visiblePhysicalCount: visible.count,
                                  cards: cards, sets: sets)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(inventory).write(to: URL(fileURLWithPath: outputPath), options: .atomic)
        print("Inventory complete: \(all.count) raw physical / \(visible.count) visible, \(cards.count - all.count) Pocket, \(sets.count) sets")
        return .success
    }

    private func deduplicate(_ urls: [URL]) -> [URL] {
        var seen = Set<URL>()
        return urls.filter { seen.insert($0).inserted }
    }
}
