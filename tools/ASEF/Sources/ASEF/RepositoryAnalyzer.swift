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
        let largest = largestFiles(in: entries)

        let markers = markerPaths.map { marker in
            RepositoryReport.Marker(
                path: marker,
                exists: fileManager.fileExists(atPath: rootURL.appendingPathComponent(marker).path)
            )
        }
        let score = makeScore(markers: markers, entries: entries)

        return RepositoryReport(
            rootPath: rootPath,
            totalFiles: entries.count,
            swiftFilesCount: swiftCount,
            markdownFilesCount: markdownCount,
            estimatedTotalLOC: totalLOC,
            largestFiles: Array(largest),
            largestSourceFiles: largestFiles(in: entries, category: .source),
            largestDocumentationFiles: largestFiles(in: entries, category: .documentation),
            largestFixtureDataFiles: largestFiles(in: entries, category: .fixtureOrData),
            markers: markers,
            ignoredDirectories: ignoredPatterns,
            score: score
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

    private let configurationFileNames: Set<String> = [
        ".gitignore",
        ".swiftformat",
        ".swiftlint.yml",
        "Makefile",
        "Package.swift",
        "project.yml"
    ]

    private let configurationExtensions: Set<String> = [
        "plist",
        "toml",
        "xcconfig",
        "yaml",
        "yml"
    ]

    private let agenticMarkerPaths = [
        "AGENTS.md",
        "CLAUDE.md",
        "Docs/agents/repo-map.md",
        "AIEngineering/README.md"
    ]

    private let buildMarkerPaths = [
        "Makefile",
        "project.yml"
    ]

    private let semanticMarkerPaths = [
        ".codegraph"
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
        return RepositoryReport.FileEntry(
            path: path,
            lines: lines,
            bytes: data.count,
            category: category(for: path, lines: lines)
        )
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

    private func largestFiles(
        in entries: [RepositoryReport.FileEntry],
        category: RepositoryReport.FileCategory? = nil
    ) -> [RepositoryReport.FileEntry] {
        entries
            .filter { entry in
                guard let category else {
                    return true
                }
                return entry.category == category
            }
            .sorted {
                if $0.lines == $1.lines {
                    return $0.path < $1.path
                }
                return $0.lines > $1.lines
            }
            .prefix(10)
            .map { $0 }
    }

    private func category(for path: String, lines: Int) -> RepositoryReport.FileCategory {
        let lowercasedPath = path.lowercased()
        let fileName = URL(fileURLWithPath: path).lastPathComponent
        let fileExtension = URL(fileURLWithPath: path).pathExtension.lowercased()

        if lowercasedPath.contains(".xcodeproj/")
            || lowercasedPath.contains(".xcworkspace/")
            || lowercasedPath.contains(".build/")
            || lowercasedPath.contains("deriveddata/")
            || lowercasedPath.contains("generated") {
            return .generatedOrBuild
        }

        if lowercasedPath.contains("fixtures/")
            || lowercasedPath.contains("/fixtures")
            || lowercasedPath.contains("mockdata/")
            || lowercasedPath.contains("mock-data/")
            || fileExtension == "xcstrings"
            || (fileExtension == "json" && lines > 400) {
            return .fixtureOrData
        }

        if lowercasedPath.contains("/tests/")
            || lowercasedPath.contains("tests/")
            || fileName.hasSuffix("Tests.swift") {
            return .test
        }

        if fileExtension == "md" {
            return .documentation
        }

        if configurationFileNames.contains(fileName) || configurationExtensions.contains(fileExtension) {
            return .configuration
        }

        if fileExtension == "swift" {
            return .source
        }

        return .other
    }

    private func makeScore(
        markers: [RepositoryReport.Marker],
        entries: [RepositoryReport.FileEntry]
    ) -> RepositoryScore {
        let markerLookup = Dictionary(uniqueKeysWithValues: markers.map { ($0.path, $0.exists) })
        let agentReadiness = scoreMarkers(agenticMarkerPaths, markerLookup: markerLookup, maximum: 40)
        let buildReadiness = scoreMarkers(buildMarkerPaths, markerLookup: markerLookup, maximum: 20)
        let semanticReadiness = scoreMarkers(semanticMarkerPaths, markerLookup: markerLookup, maximum: 15)
        let tokenEfficiency = tokenEfficiencyScore(entries: entries)

        let total = agentReadiness + buildReadiness + semanticReadiness + tokenEfficiency
        let breakdown = [
            RepositoryScore.Area(name: "Agent Readiness", score: agentReadiness, maximum: 40),
            RepositoryScore.Area(name: "Build Readiness", score: buildReadiness, maximum: 20),
            RepositoryScore.Area(name: "Semantic Readiness", score: semanticReadiness, maximum: 15),
            RepositoryScore.Area(name: "Token Efficiency", score: tokenEfficiency, maximum: 25)
        ]

        return RepositoryScore(
            total: total,
            maximum: 100,
            label: "Preliminary Agentic Repository Score",
            breakdown: breakdown,
            recommendations: recommendations(
                markerLookup: markerLookup,
                entries: entries,
                tokenEfficiency: tokenEfficiency
            )
        )
    }

    private func scoreMarkers(
        _ paths: [String],
        markerLookup: [String: Bool],
        maximum: Int
    ) -> Int {
        guard paths.isEmpty == false else {
            return maximum
        }

        let present = paths.filter { markerLookup[$0] == true }.count
        return Int((Double(present) / Double(paths.count) * Double(maximum)).rounded())
    }

    private func tokenEfficiencyScore(entries: [RepositoryReport.FileEntry]) -> Int {
        let penalty = min(25, entries.reduce(0) { partial, entry in
            partial + tokenPenalty(for: entry)
        })
        return max(0, 25 - penalty)
    }

    private func tokenPenalty(for entry: RepositoryReport.FileEntry) -> Int {
        switch entry.category {
        case .source:
            if entry.lines > 800 {
                return 5
            }
            if entry.lines > 400 {
                return 2
            }
            return 0
        case .documentation:
            if entry.lines > 800 {
                return 3
            }
            if entry.lines > 400 {
                return 1
            }
            return 0
        case .test:
            return entry.lines > 800 ? 2 : 0
        case .fixtureOrData, .generatedOrBuild, .configuration, .other:
            return 0
        }
    }

    private func recommendations(
        markerLookup: [String: Bool],
        entries: [RepositoryReport.FileEntry],
        tokenEfficiency: Int
    ) -> [String] {
        var result: [String] = []

        for marker in agenticMarkerPaths + buildMarkerPaths + semanticMarkerPaths where markerLookup[marker] != true {
            result.append("Add or restore `\(marker)` if it is intentional for this repo.")
        }

        let criticalSourceFiles = entries.filter { $0.category == .source && $0.lines > 800 }.count
        let warningSourceFiles = entries.filter { $0.category == .source && $0.lines > 400 && $0.lines <= 800 }.count
        let largeDocumentationFiles = entries.filter { $0.category == .documentation && $0.lines > 400 }.count
        let criticalTestFiles = entries.filter { $0.category == .test && $0.lines > 800 }.count
        let largeFixtureDataFiles = entries.filter { $0.category == .fixtureOrData && $0.lines > 800 }.count

        if criticalSourceFiles > 0 {
            result.append("Split or map \(criticalSourceFiles) source file(s) above 800 LOC before broad agent reads.")
        } else if warningSourceFiles > 0 {
            result.append("Prefer symbol-level navigation for \(warningSourceFiles) source file(s) above 400 LOC.")
        }

        if largeDocumentationFiles > 0 {
            result.append("Keep \(largeDocumentationFiles) large documentation file(s) behind on-demand links.")
        }

        if criticalTestFiles > 0 {
            result.append("Use focused test-name searches for \(criticalTestFiles) test file(s) above 800 LOC.")
        }

        if largeFixtureDataFiles > 0 {
            result.append("Large fixture/data files are reported separately and do not reduce Token Efficiency.")
        }

        if tokenEfficiency == 25, result.isEmpty {
            result.append("Baseline markers are present; continue using repo-map, CodeGraph, and focused rg before broad reads.")
        }

        return result
    }
}
