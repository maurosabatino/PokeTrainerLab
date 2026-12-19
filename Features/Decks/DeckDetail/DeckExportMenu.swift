import PokeTrainerLabDomain
import SwiftUI

struct DeckExportMenu: View {
    @Environment(\.competitionRepository) private var repository
    @Environment(\.userProfileRepository) private var userProfileRepository
    @State private var statistics: MatchStatistics?
    @State private var isShareQRPresented = false
    @State private var isDeckListPDFPresented = false
    @State private var fileExport: DeckFileExporter.Output?

    let deck: Deck
    let cardsByVariantID: [String: PokemonCard]
    let list: String
    let gaps: [CardGap]
    let logger: AppLogger?
    let onCopy: (DeckExportFormat) -> Void

    var body: some View {
        Menu {
            Button { onCopy(.ptcgl) } label: {
                Label(L10n.Decks.Competition.copyDeckPTCGL, systemImage: "doc.on.doc")
            }
            Button { onCopy(.limitless) } label: {
                Label(L10n.Decks.Competition.copyDeckLimitless, systemImage: "doc.on.doc")
            }
            ShareLink(item: report) {
                Label(L10n.Decks.Competition.shareDeck, systemImage: "square.and.arrow.up")
            }
            if let fileExport {
                ShareLink(item: fileExport.csvURL) {
                    Label(L10n.Decks.Export.csv, systemImage: "tablecells")
                }
                ShareLink(item: fileExport.jsonURL) {
                    Label(L10n.Decks.Export.json, systemImage: "curlybraces")
                }
            }
            Button { isShareQRPresented = true } label: {
                Label(L10n.DeckShare.menu, systemImage: "qrcode")
            }
            Button { isDeckListPDFPresented = true } label: {
                Label(L10n.Decks.PDFExport.menu, systemImage: "doc.richtext")
            }
            .accessibilityIdentifier("deckListPDF.open")
        } label: {
            Image(systemName: "square.and.arrow.up")
        }
        .accessibilityLabel(L10n.Decks.Competition.shareDeck)
        .sheet(isPresented: $isShareQRPresented) {
            DeckShareQRView(deck: deck, cardsByVariantID: cardsByVariantID)
        }
        .sheet(isPresented: $isDeckListPDFPresented) {
            OfficialDeckListExportView(
                deck: deck, cardsByVariantID: cardsByVariantID,
                userProfileRepository: userProfileRepository, logger: logger
            )
        }
        .task(id: fileExportKey) {
            do {
                fileExport = try DeckFileExporter().export(
                    deck: deck, cardsByVariantID: cardsByVariantID
                )
            } catch {
                logger?.error("Could not write deck CSV/JSON export: \(error)")
                fileExport = nil
            }
        }
        .task(id: deck.id) {
            do {
                guard let repository else { return }
                let records = try await repository.matches(deckID: deck.id)
                try Task.checkCancellation()
                statistics = ComputeMatchStatisticsUseCase().overall(matches: records)
            } catch is CancellationError {
                return
            } catch {
                logger?.error("Could not load results for deck sharing: \(error)")
            }
        }
    }

    /// Regenerates the CSV/JSON files when the deck content or the
    /// loaded catalog metadata changes.
    private var fileExportKey: String {
        "\(deck.id)-\(deck.totalCardsCount)-\(deck.unresolvedImportLines.count)-\(cardsByVariantID.count)"
    }

    private var report: String {
        var sections = [deck.name, list]
        if !gaps.isEmpty {
            let missing = gaps.map { "\($0.missing) × \($0.name)" }.joined(separator: "\n")
            sections.append("\(L10n.Decks.Detail.missingCardsHeader)\n\(missing)")
        }
        if let statistics, statistics.totalMatches > 0 {
            let percentage = statistics.winRate.formatted(.percent.precision(.fractionLength(0...1)))
            sections.append("\(L10n.Decks.Competition.statistics)\n\(L10n.Decks.Competition.record(statistics)) · \(percentage)")
        }
        return sections.joined(separator: "\n\n")
    }
}
