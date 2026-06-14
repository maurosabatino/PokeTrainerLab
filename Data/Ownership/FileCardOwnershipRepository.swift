import Foundation

actor FileCardOwnershipRepository: CardOwnershipRepository {
    private let fileURL: URL
    private let fileManager: FileManager
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(
        fileURL: URL,
        fileManager: FileManager = .default
    ) {
        self.fileURL = fileURL
        self.fileManager = fileManager

        let encoder = JSONEncoder()
        encoder.outputFormatting = [
            .prettyPrinted,
            .sortedKeys
        ]
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder
    }

    init(
        fileManager: FileManager = .default
    ) throws {
        let applicationSupportURL = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )

        self.init(
            fileURL: applicationSupportURL
                .appendingPathComponent("Ownership", isDirectory: true)
                .appendingPathComponent("ownerships.json"),
            fileManager: fileManager
        )
    }

    func ownerships() async throws -> [CardOwnership] {
        try loadEnvelope().ownerships
    }

    func ownership(for variantID: String) async throws -> CardOwnership? {
        try loadEnvelope()
            .ownerships
            .first { ownership in
                ownership.variantID == variantID
            }
    }

    func save(_ ownership: CardOwnership) async throws {
        var envelope = try loadEnvelope()
        var ownershipsByVariantID = Dictionary(
            uniqueKeysWithValues: envelope.ownerships.map { ownership in
                (
                    ownership.variantID,
                    ownership
                )
            }
        )

        if ownership.isOwned {
            ownershipsByVariantID[ownership.variantID] = ownership
        } else {
            ownershipsByVariantID.removeValue(
                forKey: ownership.variantID
            )
        }

        envelope = CardOwnershipStorageEnvelope(
            version: envelope.version,
            ownerships: ownershipsByVariantID
                .values
                .sorted { lhs, rhs in
                    lhs.variantID < rhs.variantID
                }
        )

        try saveEnvelope(envelope)
    }

    func deleteOwnership(for variantID: String) async throws {
        let envelope = try loadEnvelope()

        let updatedOwnerships = envelope
            .ownerships
            .filter { ownership in
                ownership.variantID != variantID
            }

        try saveEnvelope(
            CardOwnershipStorageEnvelope(
                version: envelope.version,
                ownerships: updatedOwnerships
            )
        )
    }

    private func loadEnvelope() throws -> CardOwnershipStorageEnvelope {
        do {
            let data = try Data(contentsOf: fileURL)
            let envelope = try decoder.decode(CardOwnershipStorageEnvelope.self, from: data)
            guard envelope.version == 1 else {
                throw FileCardOwnershipRepositoryError.unsupportedVersion(envelope.version)
            }
            return envelope
        } catch let error as NSError
            where error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError
        {
            return CardOwnershipStorageEnvelope(ownerships: [])
        }
    }

    private func saveEnvelope(_ envelope: CardOwnershipStorageEnvelope) throws {
        try fileManager.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let data = try encoder.encode(envelope)

        try data.write(
            to: fileURL,
            options: .atomic
        )
    }
}
