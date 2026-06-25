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

    func test_markdownRendererProducesMainSections() throws {
        try writeFile("Sources/App.swift", contents: "let app = 1\n")
        let report = try RepositoryAnalyzer().analyze(path: tempURL.path)

        let markdown = MarkdownRenderer().render(report)

        XCTAssertTrue(markdown.contains("# ASEF Repository Report"))
        XCTAssertTrue(markdown.contains("## Summary"))
        XCTAssertTrue(markdown.contains("## Agentic Markers"))
        XCTAssertTrue(markdown.contains("## Largest Files"))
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
    }

    private func writeFile(_ path: String, contents: String) throws {
        let url = tempURL.appendingPathComponent(path)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try contents.write(to: url, atomically: true, encoding: .utf8)
    }
}
