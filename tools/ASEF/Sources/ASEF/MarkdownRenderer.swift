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
        lines.append("## Agentic Markers")
        lines.append("")
        for marker in report.markers {
            lines.append("- \(marker.exists ? "[x]" : "[ ]") `\(marker.path)`")
        }
        lines.append("")
        lines.append("## Largest Files")
        lines.append("")
        for file in report.largestFiles {
            lines.append("- `\(file.path)` - \(file.lines) LOC, \(file.bytes) bytes")
        }
        lines.append("")
        lines.append("## Ignored Directories")
        lines.append("")
        for pattern in report.ignoredDirectories {
            lines.append("- `\(pattern)`")
        }
        lines.append("")
        return lines.joined(separator: "\n")
    }
}
