import Foundation

public struct MarkdownRenderer {
    public init() {}

    public func render(_ report: RepositoryReport) -> String {
        var lines: [String] = []
        lines.append("# ASEF Repository Report")
        lines.append("")
        lines.append("## Summary")
        lines.append("")
        lines.append("- Root path: `\(report.rootPath)`")
        lines.append("- Total files: \(report.totalFiles)")
        lines.append("- Swift files: \(report.swiftFilesCount)")
        lines.append("- Markdown files: \(report.markdownFilesCount)")
        lines.append("- Estimated LOC: \(report.estimatedTotalLOC)")
        lines.append("")
        lines.append("## Preliminary Score")
        lines.append("")
        lines.append("- \(report.score.label): \(report.score.total)/\(report.score.maximum)")
        lines.append("")
        for area in report.score.breakdown {
            lines.append("- \(area.name): \(area.score)/\(area.maximum)")
        }
        lines.append("")
        lines.append("## Recommendations")
        lines.append("")
        for recommendation in report.score.recommendations {
            lines.append("- \(recommendation)")
        }
        lines.append("")
        lines.append("## Agentic Markers")
        lines.append("")
        for marker in report.markers {
            lines.append("- \(marker.exists ? "[x]" : "[ ]") `\(marker.path)`")
        }
        lines.append("")
        lines.append("## Largest Files")
        lines.append("")
        for file in report.largestFiles {
            lines.append(fileLine(file))
        }
        lines.append("")
        lines.append("## Largest Source Files")
        lines.append("")
        appendFiles(report.largestSourceFiles, to: &lines)
        lines.append("")
        lines.append("## Largest Documentation Files")
        lines.append("")
        appendFiles(report.largestDocumentationFiles, to: &lines)
        lines.append("")
        lines.append("## Largest Fixture/Data Files")
        lines.append("")
        appendFiles(report.largestFixtureDataFiles, to: &lines)
        lines.append("")
        lines.append("## Ignored Directories")
        lines.append("")
        for pattern in report.ignoredDirectories {
            lines.append("- `\(pattern)`")
        }
        lines.append("")
        return lines.joined(separator: "\n")
    }

    private func appendFiles(_ files: [RepositoryReport.FileEntry], to lines: inout [String]) {
        if files.isEmpty {
            lines.append("- None")
            return
        }

        for file in files {
            lines.append(fileLine(file))
        }
    }

    private func fileLine(_ file: RepositoryReport.FileEntry) -> String {
        "- `\(file.path)` - \(file.lines) LOC, \(file.bytes) bytes, \(file.category.rawValue)"
    }
}
