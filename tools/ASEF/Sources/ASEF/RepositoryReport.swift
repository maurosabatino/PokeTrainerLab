import Foundation

public struct RepositoryReport: Codable, Equatable {
    public enum FileCategory: String, Codable, Equatable {
        case source
        case documentation
        case test
        case fixtureOrData = "fixture_or_data"
        case generatedOrBuild = "generated_or_build"
        case configuration
        case other
    }

    public struct Marker: Codable, Equatable {
        public let path: String
        public let exists: Bool
    }

    public struct FileEntry: Codable, Equatable {
        public let path: String
        public let lines: Int
        public let bytes: Int
        public let category: FileCategory
    }

    public let rootPath: String
    public let totalFiles: Int
    public let swiftFilesCount: Int
    public let markdownFilesCount: Int
    public let estimatedTotalLOC: Int
    public let largestFiles: [FileEntry]
    public let largestSourceFiles: [FileEntry]
    public let largestDocumentationFiles: [FileEntry]
    public let largestFixtureDataFiles: [FileEntry]
    public let markers: [Marker]
    public let ignoredDirectories: [String]
    public let score: RepositoryScore
}
