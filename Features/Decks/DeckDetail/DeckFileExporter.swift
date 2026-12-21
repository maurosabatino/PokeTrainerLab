import CoreTransferable
import Foundation
import PokeTrainerLabDomain
import UniformTypeIdentifiers

/// The system requests just the selected representation when sharing.
enum DeckFileExporter {
    struct CSV: Transferable {
        let deck: Deck
        let cardsByVariantID: [String: PokemonCard]

        static var transferRepresentation: some TransferRepresentation {
            DataRepresentation(exportedContentType: .commaSeparatedText) { item in
                let csv = ExportDeckCSVUseCase().execute(deck: item.deck, cardsByVariantID: item.cardsByVariantID)
                return Data(csv.utf8)
            }
            .suggestedFileName { item in DeckFileExporter.fileBaseName(for: item.deck.name) + ".csv" }
        }
    }

    struct JSON: Transferable {
        let deck: Deck
        let cardsByVariantID: [String: PokemonCard]
        let logger: AppLogger?

        static var transferRepresentation: some TransferRepresentation {
            DataRepresentation(exportedContentType: .json) { item in
                do {
                    return try ExportDeckJSONUseCase().execute(deck: item.deck, cardsByVariantID: item.cardsByVariantID)
                } catch {
                    item.logger?.error("Could not encode deck JSON export: \(error)")
                    throw error
                }
            }
            .suggestedFileName { item in DeckFileExporter.fileBaseName(for: item.deck.name) + ".json" }
        }
    }

    private static func fileBaseName(for deckName: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let sanitized = deckName.unicodeScalars
            .map { allowed.contains($0) ? Character($0) : "-" }
        let collapsed = String(sanitized)
            .split(separator: "-", omittingEmptySubsequences: true)
            .joined(separator: "-")
        return collapsed.isEmpty ? "deck" : String(collapsed.prefix(60))
    }
}
