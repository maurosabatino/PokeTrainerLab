import Foundation

public struct RepositoryReport: Codable, Equatable {
    public struct Marker: Codable, Equatable {
        public let path: String
        public let exists: Bool
    }

    public struct FileEntry: Codable, Equatable {
        public let path: String
        public let lines: Int
        public let bytes: Int
    }

    public let rootPath: String
    public let totalFiles: Int
    public let swiftFilesCount: Int
    public let markdownFilesCount: Int
    public let estimatedTotalLOC: Int
    public let largestFiles: [FileEntry]
    public let markers: [Marker]
    public let ignoredDirectories: [String]
}
