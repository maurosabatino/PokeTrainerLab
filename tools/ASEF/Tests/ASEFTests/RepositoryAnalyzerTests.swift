import Foundation
import Testing
@testable import ASEF

@Suite(.serialized)
final class RepositoryAnalyzerTests {
    private var tempURL: URL!

    init() throws {
        tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("asef-tests-\(UUID().uuidString)", isDirectory: true)
            .standardizedFileURL
        try FileManager.default.createDirectory(at: tempURL, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: tempURL)
    }

    @Test
    func test_analyzerIgnoresExcludedDirectories() throws {
        try writeFile("Sources/App.swift", contents: "let app = 1\n")
        try writeFile(".build/Generated.swift", contents: "let ignored = 1\n")
        try writeFile(".codegraph/cache.txt", contents: "ignored\n")
        try writeFile("Demo.xcodeproj/project.pbxproj", contents: "ignored\n")

        let report = try RepositoryAnalyzer().analyze(path: tempURL.path)

        #expect((report.totalFiles) == 1)
        #expect((report.swiftFilesCount) == 1)
        #expect((report.largestFiles.first?.path) == "Sources/App.swift")
    }

    @Test
    func test_analyzerCountsSwiftAndMarkdownFiles() throws {
        try writeFile("Sources/App.swift", contents: "let app = 1\n")
        try writeFile("Docs/README.md", contents: "# Docs\n")
        try writeFile("notes.txt", contents: "note\n")

        let report = try RepositoryAnalyzer().analyze(path: tempURL.path)

        #expect((report.totalFiles) == 3)
        #expect((report.swiftFilesCount) == 1)
        #expect((report.markdownFilesCount) == 1)
    }

    @Test
    func test_analyzerDetectsAgenticMarkers() throws {
        try writeFile("AGENTS.md", contents: "# Agents\n")
        try writeFile("CLAUDE.md", contents: "# Claude\n")
        try writeFile("Docs/agents/repo-map.md", contents: "# Repo Map\n")
        try writeFile("AIEngineering/README.md", contents: "# Lab\n")
        try writeFile("Makefile", contents: "agent-check:\n")
        try writeFile("project.yml", contents: "name: Demo\n")
        try FileManager.default.createDirectory(
            at: tempURL.appendingPathComponent(".codegraph"),
            withIntermediateDirectories: true
        )

        let report = try RepositoryAnalyzer().analyze(path: tempURL.path)
        let markers = Dictionary(uniqueKeysWithValues: report.markers.map { ($0.path, $0.exists) })

        #expect(markers["AGENTS.md"] == true)
        #expect(markers["CLAUDE.md"] == true)
        #expect(markers["Docs/agents/repo-map.md"] == true)
        #expect(markers["AIEngineering/README.md"] == true)
        #expect(markers[".codegraph"] == true)
        #expect(markers["Makefile"] == true)
        #expect(markers["project.yml"] == true)
    }

    @Test
    func test_scoreIsHighWhenMarkersArePresent() throws {
        try writeFile("AGENTS.md", contents: "# Agents\n")
        try writeFile("CLAUDE.md", contents: "# Claude\n")
        try writeFile("Docs/agents/repo-map.md", contents: "# Repo Map\n")
        try writeFile("AIEngineering/README.md", contents: "# Lab\n")
        try writeFile("Makefile", contents: "agent-check:\n")
        try writeFile("project.yml", contents: "name: Demo\n")
        try FileManager.default.createDirectory(
            at: tempURL.appendingPathComponent(".codegraph"),
            withIntermediateDirectories: true
        )
        try writeFile("Sources/App.swift", contents: "let app = 1\n")

        let report = try RepositoryAnalyzer().analyze(path: tempURL.path)

        #expect((report.score.total) >= 90)
        #expect((report.score.breakdown.first?.name) == "Agent Readiness")
    }

    @Test
    func test_scorePenalizesLargeFiles() throws {
        try writeBaselineMarkers()
        try writeFile("Large.swift", contents: repeatedLines(801))

        let report = try RepositoryAnalyzer().analyze(path: tempURL.path)
        let tokenScore = try #require(report.score.breakdown.first { $0.name == "Token Efficiency" })

        #expect((tokenScore.score) < (tokenScore.maximum))
        #expect(report.score.recommendations.contains { $0.contains("above 800 LOC") })
    }

    @Test
    func test_largeJSONFixtureDoesNotPenalizeTokenEfficiency() throws {
        try writeBaselineMarkers()
        try writeFile("Resources/MockData/cards.json", contents: repeatedLines(1_200))

        let report = try RepositoryAnalyzer().analyze(path: tempURL.path)
        let tokenScore = try tokenEfficiencyScore(from: report)

        #expect((tokenScore.score) == (tokenScore.maximum))
        #expect((report.largestFixtureDataFiles.first?.category) == .fixtureOrData)
    }

    @Test
    func test_largeSwiftSourcePenalizesTokenEfficiency() throws {
        try writeBaselineMarkers()
        try writeFile("Sources/LargeViewModel.swift", contents: repeatedLines(801))

        let report = try RepositoryAnalyzer().analyze(path: tempURL.path)
        let tokenScore = try tokenEfficiencyScore(from: report)

        #expect((tokenScore.score) == 20)
        #expect((report.largestSourceFiles.first?.category) == .source)
    }

    @Test
    func test_largeMarkdownPenalizesLessThanSource() throws {
        let markdownRoot = tempURL.appendingPathComponent("markdown", isDirectory: true)
        let sourceRoot = tempURL.appendingPathComponent("source", isDirectory: true)
        try FileManager.default.createDirectory(at: markdownRoot, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: sourceRoot, withIntermediateDirectories: true)

        try writeBaselineMarkers(rootURL: markdownRoot)
        try writeFile("Docs/large.md", contents: repeatedLines(801), rootURL: markdownRoot)
        try writeBaselineMarkers(rootURL: sourceRoot)
        try writeFile("Sources/LargeViewModel.swift", contents: repeatedLines(801), rootURL: sourceRoot)

        let markdownReport = try RepositoryAnalyzer().analyze(path: markdownRoot.path)
        let sourceReport = try RepositoryAnalyzer().analyze(path: sourceRoot.path)
        let markdownTokenScore = try tokenEfficiencyScore(from: markdownReport)
        let sourceTokenScore = try tokenEfficiencyScore(from: sourceReport)

        #expect((markdownTokenScore.score) > (sourceTokenScore.score))
        #expect((markdownReport.largestDocumentationFiles.first?.category) == .documentation)
    }

    @Test
    func test_markdownRendererProducesMainSections() throws {
        try writeFile("Sources/App.swift", contents: "let app = 1\n")
        let report = try RepositoryAnalyzer().analyze(path: tempURL.path)

        let markdown = MarkdownRenderer().render(report)

        #expect(markdown.contains("# ASEF Repository Report"))
        #expect(markdown.contains("## Summary"))
        #expect(markdown.contains("## Preliminary Score"))
        #expect(markdown.contains("## Recommendations"))
        #expect(markdown.contains("## Agentic Markers"))
        #expect(markdown.contains("## Largest Files"))
        #expect(markdown.contains("## Largest Source Files"))
        #expect(markdown.contains("## Largest Documentation Files"))
        #expect(markdown.contains("## Largest Fixture/Data Files"))
        #expect(markdown.contains("## Ignored Directories"))
    }

    @Test
    func test_jsonRendererProducesValidJSON() throws {
        try writeFile("Sources/App.swift", contents: "let app = 1\n")
        let report = try RepositoryAnalyzer().analyze(path: tempURL.path)

        let json = try JSONRenderer().render(report)
        let data = try #require(json.data(using: .utf8))
        let decoded = try JSONDecoder().decode(RepositoryReport.self, from: data)

        #expect((decoded.rootPath) == (report.rootPath))
        #expect((decoded.totalFiles) == (report.totalFiles))
        #expect((decoded.score.total) == (report.score.total))
    }

    @Test
    func test_jsonRendererIncludesScore() throws {
        try writeFile("Sources/App.swift", contents: "let app = 1\n")
        let report = try RepositoryAnalyzer().analyze(path: tempURL.path)

        let json = try JSONRenderer().render(report)

        #expect(json.contains("\"score\""))
        #expect(json.contains("Preliminary Agentic Repository Score"))
    }

    @Test
    func test_reportContainsFileCategory() throws {
        try writeFile("Sources/App.swift", contents: "let app = 1\n")
        let report = try RepositoryAnalyzer().analyze(path: tempURL.path)

        let entry = try #require(report.largestFiles.first)
        let json = try JSONRenderer().render(report)

        #expect((entry.category) == .source)
        #expect(json.contains("\"category\""))
        #expect(json.contains("\"source\""))
    }

    private func writeBaselineMarkers(rootURL: URL? = nil) throws {
        let rootURL = rootURL ?? tempURL!
        try writeFile("AGENTS.md", contents: "# Agents\n", rootURL: rootURL)
        try writeFile("CLAUDE.md", contents: "# Claude\n", rootURL: rootURL)
        try writeFile("Docs/agents/repo-map.md", contents: "# Repo Map\n", rootURL: rootURL)
        try writeFile("AIEngineering/README.md", contents: "# Lab\n", rootURL: rootURL)
        try writeFile("Makefile", contents: "agent-check:\n", rootURL: rootURL)
        try writeFile("project.yml", contents: "name: Demo\n", rootURL: rootURL)
        try FileManager.default.createDirectory(
            at: rootURL.appendingPathComponent(".codegraph"),
            withIntermediateDirectories: true
        )
    }

    private func tokenEfficiencyScore(from report: RepositoryReport) throws -> RepositoryScore.Area {
        try #require(report.score.breakdown.first { $0.name == "Token Efficiency" })
    }

    private func writeFile(_ path: String, contents: String, rootURL: URL? = nil) throws {
        let url = (rootURL ?? tempURL!).appendingPathComponent(path)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try contents.write(to: url, atomically: true, encoding: .utf8)
    }

    private func repeatedLines(_ count: Int) -> String {
        Array(repeating: "let value = 1", count: count).joined(separator: "\n")
    }
}
