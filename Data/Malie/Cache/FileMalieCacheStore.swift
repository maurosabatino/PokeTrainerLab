import Foundation

final class FileMalieCacheStore: MalieCacheStore {
    private let directoryURL: URL
    private let fileManager: FileManager

    init(
        directoryURL: URL,
        fileManager: FileManager = .default
    ) {
        self.directoryURL = directoryURL
        self.fileManager = fileManager
    }

    convenience init(fileManager: FileManager = .default) throws {
        let applicationSupportURL = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )

        self.init(
            directoryURL: applicationSupportURL
                .appendingPathComponent("MalieCache", isDirectory: true),
            fileManager: fileManager
        )
    }

    func data(for key: MalieCacheKey) throws -> Data? {
        let url = fileURL(for: key)

        guard fileManager.fileExists(atPath: url.path) else {
            return nil
        }

        return try Data(contentsOf: url)
    }

    func save(_ data: Data, for key: MalieCacheKey) throws {
        try fileManager.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true
        )

        try data.write(
            to: fileURL(for: key),
            options: .atomic
        )
    }

    private func fileURL(for key: MalieCacheKey) -> URL {
        directoryURL.appendingPathComponent(key.rawValue)
    }
}
