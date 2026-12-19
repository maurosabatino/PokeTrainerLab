import Foundation
import Observation
import PokeTrainerLabDomain

/// Versioned export of private user data. Public catalog records are downloaded separately.
struct UserDataBackup: Codable, Sendable {
    static let currentVersion = 2
    let version: Int
    let exportedAt: Date
    let decks: [Deck]
    let profile: UserProfile
    let deckNotes: [DeckNote]?
    let ownership: [CardOwnership]?
    let competition: CompetitionBackup?
    /// v1.1 deep collection. Optional inside the existing backup
    /// version: older backups decode as nil, older builds ignore it.
    let deepCollection: DeepCollectionBackup?

    init(
        exportedAt: Date, decks: [Deck], profile: UserProfile, deckNotes: [DeckNote]? = nil,
        ownership: [CardOwnership]? = nil, competition: CompetitionBackup? = nil,
        deepCollection: DeepCollectionBackup? = nil
    ) {
        version = Self.currentVersion
        self.exportedAt = exportedAt
        self.decks = decks
        self.profile = profile
        self.deckNotes = deckNotes
        self.ownership = ownership
        self.competition = competition
        self.deepCollection = deepCollection
    }
}

enum BackupSerializer {
    static func collectionCSV(cards: [PokemonCard], ownerships: [CardOwnership]) -> (csv: String, skipped: Int) {
        collectionCSV(summaries: cards.map(CardSummary.init(card:)), ownerships: ownerships)
    }

    /// Summary variant: the CSV needs language, set, number, name
    /// and foil only, never the card payloads.
    static func collectionCSV(
        summaries: [CardSummary],
        ownerships: [CardOwnership]
    ) -> (csv: String, skipped: Int) {
        let cardsByID = Dictionary(
            summaries.sorted { $0.language.identifier < $1.language.identifier }.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var lines = ["Type,Locale,Id,Number,Name,Variant,Quantity"]
        var skipped = 0
        let owned = ownerships.filter { $0.copiesCount > 0 }.sorted { $0.variantID < $1.variantID }
        for ownership in owned {
            guard let card = cardsByID[ownership.variantID] else {
                skipped += 1
                continue
            }
            let fields = [
                "collection",
                card.language.identifier,
                "\(card.setCode)-\(card.collectorNumber.numerator)",
                card.collectorNumber.numerator,
                card.name,
                card.foil?.type ?? "Normal",
                String(ownership.copiesCount)
            ]
            lines.append(fields.map(escapeCSVField).joined(separator: ","))
        }
        return (lines.joined(separator: "\n") + "\n", skipped)
    }

    static func escapeCSVField(_ field: String) -> String {
        // Shared escaper: RFC 4180 quoting (\r included — the importer
        // normalises it to a newline, so an unquoted carriage return
        // would split the record on re-import) plus formula-injection
        // neutralisation for spreadsheet opens.
        CSVFieldEscaper.escape(field)
    }

    static func backupJSON(_ backup: UserDataBackup) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(backup)
    }

    /// Generous for decks/notes/matches/ownership JSON, small enough that
    /// a wrong file picked in the restore picker cannot exhaust memory
    /// during decode.
    static let maxBackupBytes = 32 * 1024 * 1024

    static func decodeBackup(_ data: Data) throws -> UserDataBackup {
        guard data.count <= maxBackupBytes else {
            throw BackupError.fileTooLarge(limitBytes: maxBackupBytes)
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let backup = try decoder.decode(UserDataBackup.self, from: data)
        guard (1...UserDataBackup.currentVersion).contains(backup.version) else {
            throw BackupError.unsupportedVersion(backup.version)
        }
        let deckIDs = Set(backup.decks.map(\.id))
        let notesAreAttached = (backup.deckNotes ?? []).allSatisfy { deckIDs.contains($0.deckID) }
        guard notesAreAttached else {
            throw BackupError.orphanedDeckNote
        }
        let ownership = backup.ownership ?? []
        let matches = backup.competition?.matches ?? []
        let variants = backup.competition?.variants ?? []
        let assessments = backup.competition?.assessments ?? []
        // Bounds for a user-picked file: generous for a real library,
        // small enough that restore loops and computed counts stay sane.
        // Orphaned matches/variants/assessments (deck deleted after the
        // match was recorded) are legitimate history and stay allowed;
        // only shape and magnitude are validated here.
        let shapeIsValid = backup.decks.count <= 1_000
            && backup.decks.allSatisfy { deck in
                deck.name.count <= 500 && deck.cards.count <= 500
                    && deck.unresolvedImportLines.count <= 500
                    && Set(deck.cards.map(\.id)).count == deck.cards.count
                    && deck.cards.allSatisfy {
                        (0...100).contains($0.quantity)
                            && $0.variantID.count <= 200
                            && $0.deckLimitID.count <= 200
                    }
                    && deck.unresolvedImportLines.allSatisfy {
                        // Same generous magnitude bound as deck cards:
                        // an unchecked quantity here (e.g. Int.max)
                        // would overflow every deck total after restore.
                        (1...100).contains($0.quantity)
                            && $0.name.count <= 500
                            && $0.setCode.count <= 200
                            && $0.collectorNumber.count <= 200
                    }
            }
            && ownership.count <= 100_000
            && ownership.allSatisfy { $0.copiesCount <= 1_000_000 && $0.variantID.count <= 200 }
            && matches.count <= 50_000
            && matches.allSatisfy {
                $0.opponentArchetype.name.count <= 200
                    && ($0.notes?.count ?? 0) <= 10_000
                    && ($0.battleLog?.count ?? 0) <= 500_000
            }
            && variants.count <= 10_000
            && variants.allSatisfy { variant in
                variant.name.count <= 500 && variant.entries.count <= 500
                    && variant.entries.allSatisfy {
                        (0...100).contains($0.quantity) && $0.deckLimitID.count <= 200
                    }
            }
            && assessments.count <= 50_000
            && assessments.allSatisfy { $0.opponentArchetype.name.count <= 200 }
            && deepIsValid(backup.deepCollection)
        guard shapeIsValid else { throw BackupError.invalidContents }
        let variantIDs = Set(variants.map(\.id))
        let ownershipIsValid = ownership.allSatisfy { !$0.variantID.isEmpty && $0.copiesCount >= 0 }
        let matchVariantsAreValid = matches.allSatisfy { match in
            match.deckVariantID.map { variantIDs.contains($0) } ?? true
        }
        let notes = backup.deckNotes ?? []
        guard deckIDs.count == backup.decks.count,
              Set(notes.map(\.deckID)).count == notes.count,
              Set(assessments.map(\.id)).count == assessments.count,
              Set(ownership.map(\.variantID)).count == ownership.count,
              ownershipIsValid,
              Set(matches.map(\.id)).count == matches.count,
              variantIDs.count == variants.count,
              matchVariantsAreValid else {
            throw BackupError.invalidContents
        }
        return backup
    }

    /// Bounds for the v1.1 deep-collection payload, same spirit as
    /// the rest: generous for a real library, hostile-file safe.
    private static func deepIsValid(_ deep: DeepCollectionBackup?) -> Bool {
        guard let deep else { return true }
        return deep.locations.count <= 1_000
            && deep.locations.allSatisfy { $0.name.count <= 500 && $0.note.count <= 2_000 }
            && Set(deep.locations.map(\.id)).count == deep.locations.count
            && deep.placements.count <= 100_000
            && deep.placements.allSatisfy {
                $0.variantID.count <= 200 && (0...1_000_000).contains($0.quantity)
                    && $0.positionLabel.count <= 500
            }
            && deep.ledger.count <= 200_000
            && deep.ledger.allSatisfy {
                $0.variantID.count <= 200 && abs($0.quantity) <= 1_000_000
                    && $0.counterparty.count <= 500 && $0.source.count <= 500
                    && $0.note.count <= 10_000
            }
            && Set(deep.ledger.map(\.id)).count == deep.ledger.count
            && deep.priceSnapshots.count <= 200_000
            && deep.priceSnapshots.allSatisfy {
                $0.variantID.count <= 200 && $0.amount.isFinite && $0.amount >= 0
            }
            && deep.sweepSessions.count <= 1_000
            && deep.sweepSessions.allSatisfy { $0.items.count <= 5_000 }
    }

    enum BackupError: Error {
        case fileTooLarge(limitBytes: Int)
        case unsupportedVersion(Int)
        case orphanedDeckNote
        case deckNotesUnavailable
        case competitionUnavailable
        case deepCollectionUnavailable
        case invalidContents
    }
}

@Observable
@MainActor
final class BackupExportViewModel {
    private(set) var collectionExportURL: URL?
    private(set) var backupExportURL: URL?
    private(set) var statusMessage: String?
    private(set) var errorMessage: String?
    private(set) var isWorking = false

    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository
    private let deckRepository: DeckRepository
    private let deckNoteRepository: DeckNoteRepository?
    private let competitionRepository: CompetitionBackupRepository?
    private let deepCollectionRepository: (any DeepCollectionRepository)?
    private let userProfileRepository: any UserProfileRepository
    private let logger: AppLogger?

    init(
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository,
        deckRepository: DeckRepository,
        userProfileRepository: any UserProfileRepository,
        deckNoteRepository: DeckNoteRepository? = nil,
        competitionRepository: CompetitionBackupRepository? = nil,
        deepCollectionRepository: (any DeepCollectionRepository)? = nil,
        logger: AppLogger? = nil
    ) {
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.deckNoteRepository = deckNoteRepository
        self.competitionRepository = competitionRepository
        self.deepCollectionRepository = deepCollectionRepository
        self.userProfileRepository = userProfileRepository
        self.logger = logger
    }

    func prepareCollectionExport() async {
        await run {
            // User-initiated export: resolving owned printings needs
            // only the owned rows, as summaries — not the whole
            // catalog with its JSON blobs.
            let ownerships = try await cardOwnershipRepository.ownerships()
            let summaries = try await cardRepository.cardSummaries(
                variantIDs: ownerships.filter { $0.copiesCount > 0 }.map(\.variantID)
            )
            let result = try await Self.exportCollection(summaries: summaries, ownerships: ownerships)
            collectionExportURL = result.url
            statusMessage = result.skipped > 0
                ? L10n.Settings.Backup.collectionExportedSkipping(result.skipped)
                : L10n.Settings.Backup.collectionExported
        }
    }

    func prepareBackupExport() async {
        await run {
            backupExportURL = nil
            let decks = try await deckRepository.decks()
            let notes = try await deckNoteRepository?.notes(for: decks.map(\.id)) ?? []
            let backup = UserDataBackup(
                exportedAt: Date(), decks: decks, profile: userProfileRepository.load(), deckNotes: notes,
                ownership: try await Self.orderedOwnership(from: cardOwnershipRepository),
                competition: try await competitionRepository?.competitionBackup(),
                deepCollection: try await deepCollectionRepository?.deepCollectionBackup()
            )
            backupExportURL = try await Self.exportBackup(backup)
            statusMessage = L10n.Settings.Backup.backupExported
        }
    }

    func restoreBackup(from url: URL) async {
        await run {
            let backup = try await Self.readBackup(from: url)
            try Task.checkCancellation()
            let notes = backup.deckNotes ?? []
            if !notes.isEmpty, deckNoteRepository == nil {
                throw BackupSerializer.BackupError.deckNotesUnavailable
            }
            if backup.competition != nil, competitionRepository == nil {
                throw BackupSerializer.BackupError.competitionUnavailable
            }
            if backup.deepCollection != nil, deepCollectionRepository == nil {
                throw BackupSerializer.BackupError.deepCollectionUnavailable
            }
            // Batched restore: one archive rewrite per kind and one
            // ownership transaction, instead of a full archive
            // reload/rewrite (plus `.bak`) per deck/note and a
            // transaction per ownership row (O(n²), audit
            // 2026-12-19). Empty notes still delete, as
            // `UpdateDeckNoteUseCase` did per note; note deck IDs are
            // unique in a validated backup, so partitioning the
            // batch preserves the final state.
            try await deckRepository.saveAll(backup.decks)
            if let deckNoteRepository {
                try await deckNoteRepository.saveAll(notes.filter { !$0.isEmpty })
                try await deckNoteRepository.deleteAll(
                    for: notes.filter(\.isEmpty).map(\.deckID)
                )
            }
            if let competition = backup.competition {
                try await competitionRepository?.mergeCompetitionBackup(competition)
            }
            try await cardOwnershipRepository.saveAll(backup.ownership ?? [])
            if let deepCollection = backup.deepCollection {
                // Merge, never replace: the ledger unions by id so a
                // restore cannot erase movements recorded since.
                try await deepCollectionRepository?.mergeDeepCollectionBackup(deepCollection)
            }
            userProfileRepository.save(backup.profile)
            statusMessage = L10n.Settings.Backup.restoreCompleted(backup.decks.count)
        }
    }

    func restoreFailed(_ error: Error) {
        logger?.error("Backup restore file selection failed: \(error)")
        errorMessage = L10n.Settings.Backup.restoreError
    }

    private func run(_ operation: () async throws -> Void) async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        errorMessage = nil
        do {
            try await operation()
        } catch is CancellationError {
            return
        } catch {
            logger?.error("Backup operation failed: \(error)")
            errorMessage = L10n.Settings.Backup.operationError
        }
    }

    private nonisolated static func orderedOwnership(from repository: CardOwnershipRepository) async throws -> [CardOwnership] {
        let ownerships = try await repository.ownerships()
        try Task.checkCancellation()
        return ownerships.sorted { $0.variantID < $1.variantID }
    }

    private nonisolated static func exportCollection(
        summaries: [CardSummary], ownerships: [CardOwnership]
    ) async throws -> (url: URL, skipped: Int) {
        let result = BackupSerializer.collectionCSV(summaries: summaries, ownerships: ownerships)
        try Task.checkCancellation()
        let url = try writeTemporaryFile(named: "poketrainerlab-collezione.csv", contents: Data(result.csv.utf8))
        return (url, result.skipped)
    }

    private nonisolated static func exportBackup(_ backup: UserDataBackup) async throws -> URL {
        let interval = PerformanceSignpost.begin("Backup.Encode")
        defer { PerformanceSignpost.end("Backup.Encode", interval) }
        let data = try BackupSerializer.backupJSON(backup)
        try Task.checkCancellation()
        return try writeTemporaryFile(named: "poketrainerlab-backup.json", contents: data)
    }

    private nonisolated static func readBackup(from url: URL) async throws -> UserDataBackup {
        let interval = PerformanceSignpost.begin("Backup.Decode")
        defer { PerformanceSignpost.end("Backup.Decode", interval) }
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }
        // Size-check from metadata before loading the file into memory:
        // decodeBackup's cap alone runs after the whole file is read.
        if let fileSize = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
           fileSize > BackupSerializer.maxBackupBytes {
            throw BackupSerializer.BackupError.fileTooLarge(
                limitBytes: BackupSerializer.maxBackupBytes
            )
        }
        try Task.checkCancellation()
        return try BackupSerializer.decodeBackup(Data(contentsOf: url))
    }

    private nonisolated static func writeTemporaryFile(named name: String, contents: Data) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try contents.write(to: url, options: .atomic)
        return url
    }
}
