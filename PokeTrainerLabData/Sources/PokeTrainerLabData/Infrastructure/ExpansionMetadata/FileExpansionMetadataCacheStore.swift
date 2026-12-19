import Foundation
import PokeTrainerLabDomain

public final class FileExpansionMetadataCacheStore: @unchecked Sendable, ExpansionMetadataCacheStore {
    private let directoryURL: URL
    private let fileManager: FileManager
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(
        directoryURL: URL,
        fileManager: FileManager = .default
    ) {
        self.directoryURL = directoryURL
        self.fileManager = fileManager

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder
    }

    public convenience init(fileManager: FileManager = .default) throws {
        let applicationSupportURL = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )

        self.init(
            directoryURL: applicationSupportURL
                .appendingPathComponent("ExpansionMetadataCache", isDirectory: true),
            fileManager: fileManager
        )
    }

    public func metadata(for set: CardSet) async throws -> ExpansionComputedMetadata? {
        let url = fileURL(for: set)

        guard fileManager.fileExists(atPath: url.path) else {
            return nil
        }

        guard let data = try? Data(contentsOf: url),
              let metadata = try? decoder.decode(ExpansionComputedMetadata.self, from: data)
        else {
            try? fileManager.removeItem(at: url)
            return nil
        }

        guard metadata.setHash == set.hash else {
            return nil
        }

        // Metadata computed before the set's cards were downloaded
        // counts zero slots. With an empty set hash that stale zero
        // used to stick forever and the collection rendered `0 / 0`
        // after a complete download. Treat it as a miss so it is
        // recomputed from the downloaded cards.
        guard metadata.regularSlotsCount > 0 || set.expectedCardCount == 0 else {
            try? fileManager.removeItem(at: url)
            return nil
        }

        return metadata
    }

    public func save(_ metadata: ExpansionComputedMetadata, for set: CardSet) async throws {
        try fileManager.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true
        )

        let data = try encoder.encode(metadata)

        try data.write(
            to: fileURL(for: set),
            options: .atomic
        )
    }

    private func fileURL(for set: CardSet) -> URL {
        directoryURL
            .appendingPathComponent(safeFileName(for: set))
            .appendingPathExtension("json")
    }

    private func safeFileName(for set: CardSet) -> String {
        set.id
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
            .replacingOccurrences(of: ".", with: "_")
    }
}
