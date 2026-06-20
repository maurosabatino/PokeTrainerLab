import Foundation
import PokeTrainerLabDomain

public actor FileDeckRepository: DeckRepository {
    private let fileURL: URL
    private let fileManager: FileManager
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(
        fileURL: URL,
        fileManager: FileManager = .default
    ) {
        self.fileURL = fileURL
        self.fileManager = fileManager

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder
    }

    public init(fileManager: FileManager = .default) throws {
        let applicationSupportURL = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )

        self.init(
            fileURL: applicationSupportURL
                .appendingPathComponent("Decks", isDirectory: true)
                .appendingPathComponent("decks.json"),
            fileManager: fileManager
        )
    }

    public func decks() async throws -> [Deck] {
        try loadEnvelope().decks
    }

    public func deck(id: Deck.ID) async throws -> Deck? {
        try loadEnvelope().decks.first { $0.id == id }
    }

    public func save(_ deck: Deck) async throws {
        var envelope = try loadEnvelope()
        var decksByID = Dictionary(
            uniqueKeysWithValues: envelope.decks.map { ($0.id, $0) }
        )

        decksByID[deck.id] = deck

        envelope = DeckStorageEnvelope(
            decks: decksByID.values.sorted { $0.name < $1.name }
        )

        try saveEnvelope(envelope)
    }

    public func delete(id: Deck.ID) async throws {
        let envelope = try loadEnvelope()
        let updated = envelope.decks.filter { $0.id != id }
        try saveEnvelope(DeckStorageEnvelope(decks: updated))
    }

    private func loadEnvelope() throws -> DeckStorageEnvelope {
        guard fileManager.fileExists(atPath: fileURL.path) else {
            return DeckStorageEnvelope(decks: [])
        }

        let data = try Data(contentsOf: fileURL)
        let envelope = try decoder.decode(DeckStorageEnvelope.self, from: data)

        guard envelope.version == 1 else {
            throw FileDeckRepositoryError.unsupportedVersion(envelope.version)
        }

        return envelope
    }

    private func saveEnvelope(_ envelope: DeckStorageEnvelope) throws {
        try fileManager.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let data = try encoder.encode(envelope)
        try data.write(to: fileURL, options: .atomic)
    }
}
