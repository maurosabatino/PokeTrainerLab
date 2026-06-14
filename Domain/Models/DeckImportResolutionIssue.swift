import Foundation

enum DeckImportResolutionIssue: Hashable {
    /// The set abbreviation (e.g. "BRS", "GRI") is not present in the local catalog.
    /// Older Sword & Shield / Sun & Moon sets are not synced by default.
    case setNotInCatalog(line: DeckImportLine)
    /// The set is known but no card with the given collector number was found.
    case cardNotFound(line: DeckImportLine)
    /// The card was resolved by (setAbbr, collectorNumber) but the imported name
    /// does not match the card's name in the selected language. Shown as a warning.
    case nameMismatch(line: DeckImportLine, resolvedCardName: String)
}
