import PokeTrainerLabDomain
import SwiftUI

struct DeckExportMenu: View {
    @Environment(\.competitionRepository) private var repository
    @State private var statistics: MatchStatistics?
    @State private var isShareQRPresented = false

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
            Button { isShareQRPresented = true } label: {
                Label(L10n.DeckShare.menu, systemImage: "qrcode")
            }
        } label: {
            Label(L10n.Decks.Competition.shareDeck, systemImage: "square.and.arrow.up")
        }
        .sheet(isPresented: $isShareQRPresented) {
            DeckShareQRView(deck: deck, cardsByVariantID: cardsByVariantID)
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
