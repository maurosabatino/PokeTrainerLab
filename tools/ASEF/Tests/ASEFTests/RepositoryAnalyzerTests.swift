import XCTest
@testable import ASEF

final class RepositoryAnalyzerTests: XCTestCase {
    private var tempURL: URL!

    override func setUpWithError() throws {
        tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("asef-tests-\(UUID().uuidString)", isDirectory: true)
            .standardizedFileURL
        try FileManager.default.createDirectory(at: tempURL, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempURL)
    }

    func test_analyzerIgnoresExcludedDirectories() throws {
        try writeFile("Sources/App.swift", contents: "let app = 1\n")
        try writeFile(".build/Generated.swift", contents: "let ignored = 1\n")
        try writeFile(".codegraph/cache.txt", contents: "ignored\n")
        try writeFile("Demo.xcodeproj/project.pbxproj", contents: "ignored\n")

        let report = try RepositoryAnalyzer().analyze(path: tempURL.path)

        XCTAssertEqual(report.totalFiles, 1)
        XCTAssertEqual(report.swiftFilesCount, 1)
        XCTAssertEqual(report.largestFiles.first?.path, "Sources/App.swift")
    }

    func test_analyzerCountsSwiftAndMarkdownFiles() throws {
        try writeFile("Sources/App.swift", contents: "let app = 1\n")
        try writeFile("Docs/README.md", contents: "# Docs\n")
        try writeFile("notes.txt", contents: "note\n")

        let report = try RepositoryAnalyzer().analyze(path: tempURL.path)

        XCTAssertEqual(report.totalFiles, 3)
        XCTAssertEqual(report.swiftFilesCount, 1)
        XCTAssertEqual(report.markdownFilesCount, 1)
    }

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

        XCTAssertEqual(markers["AGENTS.md"], true)
        XCTAssertEqual(markers["CLAUDE.md"], true)
        XCTAssertEqual(markers["Docs/agents/repo-map.md"], true)
        XCTAssertEqual(markers["AIEngineering/README.md"], true)
        XCTAssertEqual(markers[".codegraph"], true)
        XCTAssertEqual(markers["Makefile"], true)
        XCTAssertEqual(markers["project.yml"], true)
    }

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

        XCTAssertGreaterThanOrEqual(report.score.total, 90)
        XCTAssertEqual(report.score.breakdown.first?.name, "Agent Readiness")
    }

    func test_scorePenalizesLargeFiles() throws {
        try writeBaselineMarkers()
        try writeFile("Large.swift", contents: repeatedLines(801))

        let report = try RepositoryAnalyzer().analyze(path: tempURL.path)
        let tokenScore = try XCTUnwrap(report.score.breakdown.first { $0.name == "Token Efficiency" })

        XCTAssertLessThan(tokenScore.score, tokenScore.maximum)
        XCTAssertTrue(report.score.recommendations.contains { $0.contains("above 800 LOC") })
    }

    func test_largeJSONFixtureDoesNotPenalizeTokenEfficiency() throws {
        try writeBaselineMarkers()
        try writeFile("Resources/MockData/cards.json", contents: repeatedLines(1_200))

        let report = try RepositoryAnalyzer().analyze(path: tempURL.path)
        let tokenScore = try tokenEfficiencyScore(from: report)

        XCTAssertEqual(tokenScore.score, tokenScore.maximum)
        XCTAssertEqual(report.largestFixtureDataFiles.first?.category, .fixtureOrData)
    }

    func test_largeSwiftSourcePenalizesTokenEfficiency() throws {
        try writeBaselineMarkers()
        try writeFile("Sources/LargeViewModel.swift", contents: repeatedLines(801))

        let report = try RepositoryAnalyzer().analyze(path: tempURL.path)
        let tokenScore = try tokenEfficiencyScore(from: report)

        XCTAssertEqual(tokenScore.score, 20)
        XCTAssertEqual(report.largestSourceFiles.first?.category, .source)
    }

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

        XCTAssertGreaterThan(markdownTokenScore.score, sourceTokenScore.score)
        XCTAssertEqual(markdownReport.largestDocumentationFiles.first?.category, .documentation)
    }

    func test_markdownRendererProducesMainSections() throws {
        try writeFile("Sources/App.swift", contents: "let app = 1\n")
        let report = try RepositoryAnalyzer().analyze(path: tempURL.path)

        let markdown = MarkdownRenderer().render(report)

        XCTAssertTrue(markdown.contains("# ASEF Repository Report"))
        XCTAssertTrue(markdown.contains("## Summary"))
        XCTAssertTrue(markdown.contains("## Preliminary Score"))
        XCTAssertTrue(markdown.contains("## Recommendations"))
        XCTAssertTrue(markdown.contains("## Agentic Markers"))
        XCTAssertTrue(markdown.contains("## Largest Files"))
        XCTAssertTrue(markdown.contains("## Largest Source Files"))
        XCTAssertTrue(markdown.contains("## Largest Documentation Files"))
        XCTAssertTrue(markdown.contains("## Largest Fixture/Data Files"))
        XCTAssertTrue(markdown.contains("## Ignored Directories"))
    }

    func test_jsonRendererProducesValidJSON() throws {
        try writeFile("Sources/App.swift", contents: "let app = 1\n")
        let report = try RepositoryAnalyzer().analyze(path: tempURL.path)

        let json = try JSONRenderer().render(report)
        let data = try XCTUnwrap(json.data(using: .utf8))
        let decoded = try JSONDecoder().decode(RepositoryReport.self, from: data)

        XCTAssertEqual(decoded.rootPath, report.rootPath)
        XCTAssertEqual(decoded.totalFiles, report.totalFiles)
        XCTAssertEqual(decoded.score.total, report.score.total)
    }

    func test_jsonRendererIncludesScore() throws {
        try writeFile("Sources/App.swift", contents: "let app = 1\n")
        let report = try RepositoryAnalyzer().analyze(path: tempURL.path)

        let json = try JSONRenderer().render(report)

        XCTAssertTrue(json.contains("\"score\""))
        XCTAssertTrue(json.contains("Preliminary Agentic Repository Score"))
    }

    func test_reportContainsFileCategory() throws {
        try writeFile("Sources/App.swift", contents: "let app = 1\n")
        let report = try RepositoryAnalyzer().analyze(path: tempURL.path)

        let entry = try XCTUnwrap(report.largestFiles.first)
        let json = try JSONRenderer().render(report)

        XCTAssertEqual(entry.category, .source)
        XCTAssertTrue(json.contains("\"category\""))
        XCTAssertTrue(json.contains("\"source\""))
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
        try XCTUnwrap(report.score.breakdown.first { $0.name == "Token Efficiency" })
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
