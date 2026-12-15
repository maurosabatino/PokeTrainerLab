import Foundation
import Observation
import PokeTrainerLabDomain

/// Versioned envelope for the user-data backup file (decks + profile).
/// Collection ownership travels separately as CSV, symmetric with the
/// existing collection import format.
struct UserDataBackup: Codable, Sendable {
    static let currentVersion = 1
    let version: Int
    let exportedAt: Date
    let decks: [Deck]
    let profile: UserProfile

    init(exportedAt: Date, decks: [Deck], profile: UserProfile) {
        version = Self.currentVersion
        self.exportedAt = exportedAt
        self.decks = decks
        self.profile = profile
    }
}

enum BackupSerializer {
    static func collectionCSV(cards: [PokemonCard], ownerships: [CardOwnership]) -> (csv: String, skipped: Int) {
        let cardsByID = Dictionary(uniqueKeysWithValues: cards.map { ($0.id, $0) })
        var lines = ["Type,Locale,Id,Number,Name,Variant,Quantity"]
        var skipped = 0
        for ownership in ownerships.filter({ $0.copiesCount > 0 }).sorted(by: { $0.variantID < $1.variantID }) {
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
        guard field.contains(",") || field.contains("\"") || field.contains("\n") else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    static func backupJSON(_ backup: UserDataBackup) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(backup)
    }

    static func decodeBackup(_ data: Data) throws -> UserDataBackup {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let backup = try decoder.decode(UserDataBackup.self, from: data)
        guard backup.version == UserDataBackup.currentVersion else {
            throw BackupError.unsupportedVersion(backup.version)
        }
        return backup
    }

    enum BackupError: Error {
        case unsupportedVersion(Int)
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
    private let userProfileRepository: any UserProfileRepository
    private let logger: AppLogger?

    init(
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository,
        deckRepository: DeckRepository,
        userProfileRepository: any UserProfileRepository,
        logger: AppLogger? = nil
    ) {
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.userProfileRepository = userProfileRepository
        self.logger = logger
    }

    func prepareCollectionExport() async {
        await run {
            // User-initiated export: resolving owned printings needs the
            // catalog rows for owned variant IDs.
            let cards = try await cardRepository.cards()
            let ownerships = try await cardOwnershipRepository.ownerships()
            let result = BackupSerializer.collectionCSV(cards: cards, ownerships: ownerships)
            collectionExportURL = try writeTemporaryFile(
                named: "poketrainerlab-collezione.csv", contents: Data(result.csv.utf8)
            )
            statusMessage = result.skipped > 0
                ? L10n.Settings.Backup.collectionExportedSkipping(result.skipped)
                : L10n.Settings.Backup.collectionExported
        }
    }

    func prepareBackupExport() async {
        await run {
            let backup = UserDataBackup(
                exportedAt: Date(),
                decks: try await deckRepository.decks(),
                profile: userProfileRepository.load()
            )
            backupExportURL = try writeTemporaryFile(
                named: "poketrainerlab-backup.json", contents: BackupSerializer.backupJSON(backup)
            )
            statusMessage = L10n.Settings.Backup.backupExported
        }
    }

    func restoreBackup(from url: URL) async {
        await run {
            let accessed = url.startAccessingSecurityScopedResource()
            defer {
                if accessed {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            let backup = try BackupSerializer.decodeBackup(Data(contentsOf: url))
            for deck in backup.decks {
                try await deckRepository.save(deck)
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
        } catch {
            logger?.error("Backup operation failed: \(error)")
            errorMessage = L10n.Settings.Backup.operationError
        }
    }

    private func writeTemporaryFile(named name: String, contents: Data) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try contents.write(to: url, options: .atomic)
        return url
    }
}
