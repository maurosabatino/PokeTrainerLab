import Foundation
import PokeTrainerLabDomain
import UIKit

/// Renders an `OfficialDeckListDocument` as a native A4 PDF whose layout
/// follows the official Play! Pokémon deck list form (format and age
/// division checkboxes, player fields, Pokémon QTY/NAME/SET/COLL #/REG
/// table, Trainer and Energy QTY/NAME tables, section and grand totals).
/// The drawing is original — no official artwork or assets are embedded,
/// only the form's field labels. Print colors are fixed black/gray so
/// the PDF stays readable whatever the device appearance is.
struct OfficialDeckListPDFRenderer {
    /// Localized warning lines printed under the totals (for example a
    /// total different from 60, or the unresolved-cards heading). The
    /// unresolved rows themselves come from the document.
    struct Input {
        let document: OfficialDeckListDocument
        let warningLines: [String]
    }

    /// A4 at 72 dpi.
    static let pageSize = CGSize(width: 595.28, height: 841.89)

    func pdfData(_ input: Input) -> Data {
        let pageRect = CGRect(origin: .zero, size: Self.pageSize)
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)
        let drawer = Drawer(document: input.document, warningLines: input.warningLines)
        return renderer.pdfData { context in
            drawer.draw(in: context)
        }
    }

    /// Writes the PDF to a temporary file for `ShareLink` (share/print).
    func writeTemporaryFile(_ input: Input) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(fileName(deckName: input.document.deckName))
        try pdfData(input).write(to: url, options: .atomic)
        return url
    }

    private func fileName(deckName: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let sanitized = deckName
            .components(separatedBy: allowed.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: "-")
        return "\(sanitized.isEmpty ? "deck" : sanitized)-deck-list.pdf"
    }
}

/// Stateful page drawer: tracks the vertical cursor and page count so
/// long sections flow onto further A4 pages with repeated headers.
private final class Drawer {
    private let document: OfficialDeckListDocument
    private let warningLines: [String]
    private var context: UIGraphicsPDFRendererContext?
    private var cursorY: CGFloat = 0
    private var pageNumber = 0

    private let margin: CGFloat = 36
    private var pageWidth: CGFloat { OfficialDeckListPDFRenderer.pageSize.width }
    private var pageHeight: CGFloat { OfficialDeckListPDFRenderer.pageSize.height }
    private var contentWidth: CGFloat { pageWidth - margin * 2 }
    private var bottomLimit: CGFloat { pageHeight - margin - 16 }
    private let rowHeight: CGFloat = 15
    private let titleBarHeight: CGFloat = 20
    private let columnHeaderHeight: CGFloat = 16

    init(document: OfficialDeckListDocument, warningLines: [String]) {
        self.document = document
        self.warningLines = warningLines
    }

    func draw(in context: UIGraphicsPDFRendererContext) {
        self.context = context
        beginPage()
        drawHeader()
        drawPokemonSection()
        drawTrainerEnergySections()
        drawGrandTotal()
        drawWarnings()
    }

    // MARK: - Page plumbing

    private func beginPage() {
        context?.beginPage()
        pageNumber += 1
        cursorY = margin
        drawFooter()
    }

    private func drawFooter() {
        drawText(
            "Page \(pageNumber)",
            in: CGRect(x: margin, y: pageHeight - margin - 12, width: contentWidth, height: 12),
            font: .systemFont(ofSize: 8), color: .gray, alignment: .right
        )
    }

    /// Moves to a new page when `height` no longer fits. Returns true
    /// when a page break happened, so callers can repeat their header.
    @discardableResult
    private func ensureSpace(_ height: CGFloat) -> Bool {
        guard cursorY + height > bottomLimit else { return false }
        beginPage()
        return true
    }

    // MARK: - Header fields

    private func drawHeader() {
        drawText(
            "Play! Pokémon Deck List",
            in: CGRect(x: margin, y: cursorY, width: contentWidth * 0.7, height: 26),
            font: .systemFont(ofSize: 20, weight: .bold), color: .black
        )
        drawText(
            document.deckName,
            in: CGRect(
                x: margin + contentWidth * 0.7, y: cursorY + 8,
                width: contentWidth * 0.3, height: 16
            ),
            font: .systemFont(ofSize: 10), color: .darkGray, alignment: .right
        )
        cursorY += 34

        // Format (left) and Age Division (right) checkbox rows.
        var x = margin
        x = drawFieldLabel("FORMAT", at: x)
        x = drawCheckbox(label: "Standard", checked: document.format == .standard, at: x)
        x = drawCheckbox(label: "Expanded", checked: document.format == .expanded, at: x)
        var divisionX = margin + contentWidth * 0.52
        divisionX = drawFieldLabel("AGE DIVISION", at: divisionX)
        for division in PlayAgeDivision.allCases {
            divisionX = drawCheckbox(
                label: division.displayName,
                checked: document.ageDivision == division,
                at: divisionX
            )
        }
        cursorY += 24

        let gap: CGFloat = 12
        let nameWidth = contentWidth * 0.58
        drawFieldBox(
            label: "PLAYER NAME", value: document.playerName,
            rect: CGRect(x: margin, y: cursorY, width: nameWidth, height: 36)
        )
        drawFieldBox(
            label: "PLAYER ID", value: document.playerID,
            rect: CGRect(
                x: margin + nameWidth + gap, y: cursorY,
                width: contentWidth - nameWidth - gap, height: 36
            )
        )
        cursorY += 44
        drawFieldBox(
            label: "DATE OF BIRTH (MM/DD/YYYY)", value: document.dateOfBirthText,
            rect: CGRect(x: margin, y: cursorY, width: contentWidth * 0.34, height: 36)
        )
        drawFieldBox(
            label: "TOTAL CARDS", value: "\(document.totalCards) / 60",
            rect: CGRect(
                x: margin + contentWidth * 0.68, y: cursorY,
                width: contentWidth * 0.32, height: 36
            )
        )
        cursorY += 48
    }

    private func drawFieldLabel(_ label: String, at x: CGFloat) -> CGFloat {
        let width = textWidth(label, font: .systemFont(ofSize: 8, weight: .semibold)) + 8
        drawText(
            label,
            in: CGRect(x: x, y: cursorY + 2, width: width, height: 12),
            font: .systemFont(ofSize: 8, weight: .semibold), color: .darkGray
        )
        return x + width
    }

    private func drawCheckbox(label: String, checked: Bool, at x: CGFloat) -> CGFloat {
        let box = CGRect(x: x, y: cursorY, width: 12, height: 12)
        UIColor.black.setStroke()
        let path = UIBezierPath(rect: box)
        path.lineWidth = 1
        path.stroke()
        if checked {
            let cross = UIBezierPath()
            cross.move(to: CGPoint(x: box.minX + 2, y: box.minY + 2))
            cross.addLine(to: CGPoint(x: box.maxX - 2, y: box.maxY - 2))
            cross.move(to: CGPoint(x: box.maxX - 2, y: box.minY + 2))
            cross.addLine(to: CGPoint(x: box.minX + 2, y: box.maxY - 2))
            cross.lineWidth = 1.6
            cross.stroke()
        }
        let font = UIFont.systemFont(ofSize: 10.5, weight: checked ? .semibold : .regular)
        let width = textWidth(label, font: font) + 16
        drawText(
            label,
            in: CGRect(x: x + 16, y: cursorY - 1, width: width, height: 14),
            font: font, color: .black
        )
        return x + 16 + width
    }

    private func drawFieldBox(label: String, value: String, rect: CGRect) {
        UIColor.gray.setStroke()
        let path = UIBezierPath(rect: rect)
        path.lineWidth = 0.8
        path.stroke()
        drawText(
            label,
            in: CGRect(x: rect.minX + 6, y: rect.minY + 3, width: rect.width - 12, height: 10),
            font: .systemFont(ofSize: 7.5, weight: .semibold), color: .darkGray
        )
        drawText(
            value,
            in: CGRect(x: rect.minX + 6, y: rect.minY + 15, width: rect.width - 12, height: 18),
            font: .systemFont(ofSize: 12), color: .black
        )
    }

    // MARK: - Sections

    private func drawPokemonSection() {
        ensureSpace(titleBarHeight + columnHeaderHeight + rowHeight)
        drawSectionTitle("Pokémon", total: document.pokemonTotal, x: margin, width: contentWidth)
        cursorY += titleBarHeight
        drawPokemonColumnHeader()
        for (index, row) in document.pokemonRows.enumerated() {
            if ensureSpace(rowHeight) {
                drawSectionTitle(
                    "Pokémon (continued)", total: document.pokemonTotal,
                    x: margin, width: contentWidth
                )
                cursorY += titleBarHeight
                drawPokemonColumnHeader()
            }
            drawRowBackground(index: index, x: margin, width: contentWidth)
            let columns = pokemonColumns()
            drawCell("\(row.quantity)", column: columns[0], alignment: .center)
            drawCell(row.name, column: columns[1])
            drawCell(row.setAbbreviation, column: columns[2], alignment: .center)
            drawCell(row.collectorNumber, column: columns[3], alignment: .center)
            drawCell(row.regulationMark ?? "", column: columns[4], alignment: .center)
            cursorY += rowHeight
        }
        cursorY += 12
    }

    private func pokemonColumns() -> [CGRect] {
        let widths: [CGFloat] = [40, contentWidth - 40 - 70 - 64 - 56, 70, 64, 56]
        var columns: [CGRect] = []
        var x = margin
        for width in widths {
            columns.append(CGRect(x: x, y: 0, width: width, height: rowHeight))
            x += width
        }
        return columns
    }

    private func drawPokemonColumnHeader() {
        let columns = pokemonColumns()
        drawColumnHeaderBackground(x: margin, width: contentWidth)
        let titles = ["QTY", "NAME", "SET", "COLL #", "REG"]
        for (title, column) in zip(titles, columns) {
            drawCell(
                title, column: column, header: true,
                alignment: title == "NAME" ? .left : .center
            )
        }
        cursorY += columnHeaderHeight
    }

    /// Trainer and Energy sit side by side, like the paper form; the
    /// longer column flows to the next page when needed.
    private func drawTrainerEnergySections() {
        let gap: CGFloat = 16
        let columnWidth = (contentWidth - gap) / 2
        let energyX = margin + columnWidth + gap
        var trainerIndex = 0
        var energyIndex = 0
        var isFirstChunk = true
        while isFirstChunk
            || trainerIndex < document.trainerRows.count
            || energyIndex < document.energyRows.count {
            ensureSpace(titleBarHeight + columnHeaderHeight + rowHeight)
            let trainerTitle = isFirstChunk ? "Trainer" : "Trainer (continued)"
            let energyTitle = isFirstChunk ? "Energy" : "Energy (continued)"
            drawSectionTitle(
                trainerTitle, total: document.trainerTotal, x: margin, width: columnWidth
            )
            drawSectionTitle(
                energyTitle, total: document.energyTotal, x: energyX, width: columnWidth
            )
            // Section titles share one baseline: rewind for the second.
            cursorY += titleBarHeight
            drawNameColumnHeader(x: margin, width: columnWidth)
            drawNameColumnHeader(x: energyX, width: columnWidth)
            cursorY += columnHeaderHeight

            let availableRows = max(
                1, Int((bottomLimit - cursorY) / rowHeight)
            )
            let trainerChunk = Array(
                document.trainerRows.dropFirst(trainerIndex).prefix(availableRows)
            )
            let energyChunk = Array(
                document.energyRows.dropFirst(energyIndex).prefix(availableRows)
            )
            let chunkRows = max(trainerChunk.count, energyChunk.count, 1)
            for offset in 0..<chunkRows {
                if offset < trainerChunk.count {
                    drawNameRow(
                        trainerChunk[offset], x: margin, width: columnWidth,
                        index: trainerIndex + offset
                    )
                }
                if offset < energyChunk.count {
                    drawNameRow(
                        energyChunk[offset], x: energyX, width: columnWidth,
                        index: energyIndex + offset
                    )
                }
                cursorY += rowHeight
            }
            trainerIndex += trainerChunk.count
            energyIndex += energyChunk.count
            isFirstChunk = false
            if trainerIndex < document.trainerRows.count
                || energyIndex < document.energyRows.count {
                beginPage()
            }
        }
        cursorY += 12
    }

    private func drawNameColumnHeader(x: CGFloat, width: CGFloat) {
        drawColumnHeaderBackground(x: x, width: width)
        drawCell(
            "QTY", column: CGRect(x: x, y: 0, width: 40, height: rowHeight),
            header: true, alignment: .center
        )
        drawCell(
            "NAME", column: CGRect(x: x + 40, y: 0, width: width - 40, height: rowHeight),
            header: true
        )
    }

    private func drawNameRow(
        _ row: OfficialDeckListNameRow, x: CGFloat, width: CGFloat, index: Int
    ) {
        drawRowBackground(index: index, x: x, width: width)
        drawCell(
            "\(row.quantity)", column: CGRect(x: x, y: 0, width: 40, height: rowHeight),
            alignment: .center
        )
        drawCell(
            row.name, column: CGRect(x: x + 40, y: 0, width: width - 40, height: rowHeight)
        )
    }

    private func drawSectionTitle(_ title: String, total: Int, x: CGFloat, width: CGFloat) {
        let rect = CGRect(x: x, y: cursorY, width: width, height: titleBarHeight)
        UIColor(white: 0.16, alpha: 1).setFill()
        UIBezierPath(rect: rect).fill()
        drawText(
            title.uppercased(),
            in: CGRect(x: x + 8, y: cursorY + 4, width: width - 90, height: 14),
            font: .systemFont(ofSize: 10.5, weight: .bold), color: .white
        )
        drawText(
            "TOTAL: \(total)",
            in: CGRect(x: x + width - 90, y: cursorY + 4, width: 82, height: 14),
            font: .systemFont(ofSize: 10.5, weight: .bold), color: .white,
            alignment: .right
        )
        // Does not advance the cursor: side-by-side titles share one
        // baseline, and the caller advances past the bar.
    }

    private func drawColumnHeaderBackground(x: CGFloat, width: CGFloat) {
        UIColor(white: 0.88, alpha: 1).setFill()
        UIBezierPath(
            rect: CGRect(x: x, y: cursorY, width: width, height: columnHeaderHeight)
        ).fill()
    }

    private func drawRowBackground(index: Int, x: CGFloat, width: CGFloat) {
        if index.isMultiple(of: 2) {
            UIColor(white: 0.965, alpha: 1).setFill()
            UIBezierPath(rect: CGRect(x: x, y: cursorY, width: width, height: rowHeight)).fill()
        }
        UIColor(white: 0.82, alpha: 1).setStroke()
        let line = UIBezierPath()
        line.move(to: CGPoint(x: x, y: cursorY + rowHeight))
        line.addLine(to: CGPoint(x: x + width, y: cursorY + rowHeight))
        line.lineWidth = 0.5
        line.stroke()
    }

    private func drawCell(
        _ text: String, column: CGRect, header: Bool = false,
        alignment: NSTextAlignment = .left
    ) {
        let height = header ? columnHeaderHeight : rowHeight
        drawText(
            text,
            in: CGRect(
                x: column.minX + 4, y: cursorY + (header ? 3 : 2.5),
                width: column.width - 8, height: height - 3
            ),
            font: .systemFont(ofSize: header ? 8.5 : 10, weight: header ? .bold : .regular),
            color: .black, alignment: alignment
        )
    }

    // MARK: - Totals and warnings

    private func drawGrandTotal() {
        ensureSpace(30)
        let rect = CGRect(x: margin, y: cursorY, width: contentWidth, height: 26)
        UIColor(white: 0.16, alpha: 1).setFill()
        UIBezierPath(rect: rect).fill()
        drawText(
            "TOTAL CARDS: \(document.totalCards) / 60",
            in: CGRect(x: margin + 8, y: cursorY + 5, width: contentWidth - 16, height: 16),
            font: .systemFont(ofSize: 12, weight: .bold),
            color: document.hasTotalWarning
                ? UIColor(red: 1, green: 0.72, blue: 0.68, alpha: 1) : .white,
            alignment: .center
        )
        cursorY += 36
    }

    private func drawWarnings() {
        for line in warningLines {
            ensureSpace(14)
            drawText(
                line,
                in: CGRect(x: margin, y: cursorY, width: contentWidth, height: 13),
                font: .systemFont(ofSize: 9, weight: .semibold),
                color: UIColor(red: 0.72, green: 0.1, blue: 0.08, alpha: 1)
            )
            cursorY += 14
        }
        for row in document.unresolvedRows {
            ensureSpace(13)
            drawText(
                "\(row.quantity) × \(row.label)",
                in: CGRect(x: margin + 12, y: cursorY, width: contentWidth - 12, height: 12),
                font: .systemFont(ofSize: 9), color: .darkGray
            )
            cursorY += 13
        }
    }

    // MARK: - Text primitives

    private func drawText(
        _ text: String, in rect: CGRect, font: UIFont, color: UIColor,
        alignment: NSTextAlignment = .left
    ) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = alignment
        paragraph.lineBreakMode = .byTruncatingTail
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font, .foregroundColor: color, .paragraphStyle: paragraph
        ]
        (text as NSString).draw(in: rect, withAttributes: attributes)
    }

    private func textWidth(_ text: String, font: UIFont) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: font]).width
    }
}
