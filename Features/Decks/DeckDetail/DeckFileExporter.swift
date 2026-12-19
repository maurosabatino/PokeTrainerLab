import Foundation
import PokeTrainerLabDomain

/// Writes the standalone CSV/JSON deck files to the temporary
/// directory for `ShareLink`. Sharing copies them out; nothing is
/// kept as a second source of truth.
struct DeckFileExporter {
    struct Output {
        let csvURL: URL
        let jsonURL: URL
    }

    func export(deck: Deck, cardsByVariantID: [String: PokemonCard]) throws -> Output {
        let baseName = Self.fileBaseName(for: deck.name)
        let directory = FileManager.default.temporaryDirectory
        let csvURL = directory.appendingPathComponent("\(baseName).csv")
        let jsonURL = directory.appendingPathComponent("\(baseName).json")
        try ExportDeckCSVUseCase().execute(deck: deck, cardsByVariantID: cardsByVariantID)
            .write(to: csvURL, atomically: true, encoding: .utf8)
        try ExportDeckJSONUseCase().execute(deck: deck, cardsByVariantID: cardsByVariantID)
            .write(to: jsonURL, options: .atomic)
        return Output(csvURL: csvURL, jsonURL: jsonURL)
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
