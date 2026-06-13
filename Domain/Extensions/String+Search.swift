import Foundation

extension String {
    var normalizedForSearch: String {
        folding(
            options: [.diacriticInsensitive, .caseInsensitive],
            locale: .current
        )
        .lowercased()
        .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
