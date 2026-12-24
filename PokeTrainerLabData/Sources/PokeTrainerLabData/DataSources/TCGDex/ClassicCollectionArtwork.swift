import Foundation
import PokeTrainerLabDomain

/// The publisher's 30th Classic Collection scans are filed under sequential
/// catalogue IDs 1–30, not the original collector number printed on the card.
/// TCGdex did not have these scans at its derived CDN path. Keep authoritative
/// localized images from TCGdex when present; repair nil and the exact older
/// derived English URL on read as well as on new imports.
enum ClassicCollectionArtwork {
    static func frontURL(
        _ upstream: URL?,
        provider: CardSourceProvider?,
        setCode: String,
        collectorNumber: String,
        language: CardLanguage
    ) -> URL? {
        guard provider == .tcgDex, setCode == "30th-c", !language.identifier.lowercased().hasPrefix("ja"),
              let number = Int(collectorNumber), (1...30).contains(number) else { return upstream }

        if let upstream {
            let path = upstream.pathComponents
            guard upstream.host == "assets.tcgdex.net",
                  path.count == 6, Array(path.prefix(4)) == ["/", "en", "me", "30th-c"],
                  Int(path[4]) == number, path[5] == "high.webp" else { return upstream }
        }
        let italian = language.identifier == "it-IT"
        let localizedDirectory = italian ? "cms2-it-it" : "cms2"
        let languageCode = italian ? "IT" : "EN"
        let root = "https://www.pokemon.com/static-assets/content-assets"
        let file = "30TH-C_\(languageCode)_\(number).png"
        return URL(string: "\(root)/\(localizedDirectory)/img/cards/web/30TH-C/\(file)")
    }
}
