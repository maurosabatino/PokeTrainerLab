import PokeTrainerLabDomain
import SwiftUI

struct DeckExportMenu: View {
    @Environment(\.competitionRepository) private var repository
    @Environment(\.userProfileRepository) private var userProfileRepository
    @State private var statistics: MatchStatistics?
    @State private var isShareQRPresented = false
    @State private var isDeckListPDFPresented = false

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
            ShareLink(
                item: DeckFileExporter.CSV(deck: deck, cardsByVariantID: cardsByVariantID),
                preview: SharePreview(Text(L10n.Decks.Export.csv))
            ) {
                Label(L10n.Decks.Export.csv, systemImage: "tablecells")
            }
            ShareLink(
                item: DeckFileExporter.JSON(deck: deck, cardsByVariantID: cardsByVariantID, logger: logger),
                preview: SharePreview(Text(L10n.Decks.Export.json))
            ) {
                Label(L10n.Decks.Export.json, systemImage: "curlybraces")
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
