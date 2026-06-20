import Foundation

public extension String {
    /// Diacritic- and case-insensitive normalisation used across domain logic to
    /// compare user input or upstream strings without locale sensitivity.
    var normalizedForSearch: String {
        folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
