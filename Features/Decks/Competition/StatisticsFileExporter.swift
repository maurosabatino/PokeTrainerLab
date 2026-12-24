import Foundation
import PokeTrainerLabDomain
import UIKit

/// Writes statistics exports (CSV + PDF) to temporary files for ShareLink.
/// Both formats render the same Domain rows, so the numbers cannot drift
/// between them. Files live in the temporary directory: sharing copies
/// them out, nothing is kept as a second source of truth.
struct StatisticsFileExporter {
    struct Input {
        let title: String
        let subtitle: String
        let rows: [ExportMatchStatisticsUseCase.Row]
        let generatedAt: Date
    }

    struct Output {
        let csvURL: URL
        let pdfURL: URL
    }

    private let exportUseCase = ExportMatchStatisticsUseCase()

    func export(_ input: Input) throws -> Output {
        let directory = FileManager.default.temporaryDirectory
        let csvURL = directory.appendingPathComponent("poke-trainerlab-statistics.csv")
        let pdfURL = directory.appendingPathComponent("poke-trainerlab-statistics.pdf")
        try exportUseCase.csv(rows: input.rows)
            .write(to: csvURL, atomically: true, encoding: .utf8)
        try pdfData(input).write(to: pdfURL, options: .atomic)
        return Output(csvURL: csvURL, pdfURL: pdfURL)
    }

    private func pdfData(_ input: Input) -> Data {
        let pageRect = CGRect(x: 0, y: 0, width: 595, height: 842)
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)
        let lines = textLines(input)
        return renderer.pdfData { context in
            var cursorY: CGFloat = 48
            context.beginPage()
            for line in lines {
                let height = line.height
                if cursorY + height > pageRect.height - 48 {
                    context.beginPage()
                    cursorY = 48
                }
                line.draw(at: CGPoint(x: 48, y: cursorY))
                cursorY += height
            }
        }
    }

    private struct PDFLine {
        let text: String
        let font: UIFont
        let color: UIColor
        let spacingAfter: CGFloat

        var height: CGFloat { font.lineHeight + spacingAfter }

        func draw(at origin: CGPoint) {
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: color
            ]
            (text as NSString).draw(at: origin, withAttributes: attributes)
        }
    }

    private func textLines(_ input: Input) -> [PDFLine] {
        var lines = [
            PDFLine(
                text: input.title,
                font: .preferredFont(forTextStyle: .title2),
                color: .label,
                spacingAfter: 4
            ),
            PDFLine(
                text: input.subtitle,
                font: .preferredFont(forTextStyle: .footnote),
                color: .secondaryLabel,
                spacingAfter: 16
            )
        ]
        for row in input.rows {
            let stats = row.statistics
            let rate = stats.winRate.formatted(.percent.precision(.fractionLength(0...1)))
            let interval = stats.winRateWilsonInterval.map {
                let low = $0.lowerBound.formatted(.percent.precision(.fractionLength(0)))
                let high = $0.upperBound.formatted(.percent.precision(.fractionLength(0)))
                return " · Wilson 95% \(low)–\(high)"
            } ?? ""
            lines.append(PDFLine(
                text: "\(row.label): \(rate) (\(stats.wins)–\(stats.losses)–\(stats.ties), "
                    + "n=\(stats.totalMatches))\(interval)",
                font: .preferredFont(forTextStyle: .body),
                color: .label,
                spacingAfter: 6
            ))
        }
        return lines
    }
}
