import Foundation

public struct RepositoryAnalyzer {
    public let fileManager: FileManager

    public init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
    }

    public func analyze(path: String) throws -> RepositoryReport {
        let rootURL = URL(fileURLWithPath: path).standardizedFileURL
        let rootPath = rootURL.path
        let files = try collectFiles(rootURL: rootURL)
        let entries = files.map { fileEntry(for: $0, rootURL: rootURL) }

        let swiftCount = entries.filter { $0.path.hasSuffix(".swift") }.count
        let markdownCount = entries.filter { $0.path.hasSuffix(".md") }.count
        let totalLOC = entries.reduce(0) { $0 + $1.lines }
        let largest = entries
            .sorted {
                if $0.lines == $1.lines {
                    return $0.path < $1.path
                }
                return $0.lines > $1.lines
            }
            .prefix(10)

        return RepositoryReport(
            rootPath: rootPath,
            totalFiles: entries.count,
            swiftFilesCount: swiftCount,
            markdownFilesCount: markdownCount,
            estimatedTotalLOC: totalLOC,
            largestFiles: Array(largest),
            markers: markerPaths.map { marker in
                RepositoryReport.Marker(
                    path: marker,
                    exists: fileManager.fileExists(atPath: rootURL.appendingPathComponent(marker).path)
                )
            },
            ignoredDirectories: ignoredPatterns
        )
    }

    private let markerPaths = [
        "AGENTS.md",
        "CLAUDE.md",
        "Docs/agents/repo-map.md",
        "AIEngineering/README.md",
        ".codegraph",
        "Makefile",
        "project.yml"
    ]

    private let ignoredNames: Set<String> = [
        ".git",
        ".build",
        "DerivedData",
        ".codegraph"
    ]

    private let ignoredExtensions: Set<String> = [
        "xcodeproj",
        "xcworkspace"
    ]

    private let ignoredPatterns = [
        ".git",
        ".build",
        "DerivedData",
        ".codegraph",
        "*.xcodeproj",
        "*.xcworkspace"
    ]

    private func collectFiles(rootURL: URL) throws -> [URL] {
        var result: [URL] = []
        try walk(url: rootURL, rootURL: rootURL, files: &result)
        return result
    }

    private func walk(url: URL, rootURL: URL, files: inout [URL]) throws {
        let resourceValues = try url.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey])

        if resourceValues.isRegularFile == true {
            files.append(url)
            return
        }

        guard resourceValues.isDirectory == true else {
            return
        }

        if shouldIgnore(url: url, rootURL: rootURL) {
            return
        }

        let children = try fileManager.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [.isDirectoryKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        )

        for child in children {
            try walk(url: child, rootURL: rootURL, files: &files)
        }
    }

    private func shouldIgnore(url: URL, rootURL: URL) -> Bool {
        guard url != rootURL else {
            return false
        }

        let name = url.lastPathComponent
        if ignoredNames.contains(name) {
            return true
        }

        return ignoredExtensions.contains(url.pathExtension)
    }

    private func fileEntry(for url: URL, rootURL: URL) -> RepositoryReport.FileEntry {
        let path = relativePath(for: url, rootURL: rootURL)
        let data = (try? Data(contentsOf: url)) ?? Data()
        let text = String(data: data, encoding: .utf8) ?? ""
        let lines = text.isEmpty ? 0 : text.split(separator: "\n", omittingEmptySubsequences: false).count
        return RepositoryReport.FileEntry(path: path, lines: lines, bytes: data.count)
    }

    private func relativePath(for url: URL, rootURL: URL) -> String {
        let rootPath = rootURL.path
        let filePath = url.standardizedFileURL.path
        guard filePath.hasPrefix(rootPath) else {
            return filePath
        }

        let relative = filePath.dropFirst(rootPath.count)
        return relative.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }
}
