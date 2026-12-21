import Foundation
import PokeTrainerLabDomain

/// Optional presentation-only layers. All three images come from the same
/// localized TCGL printing, so an etch is never drawn over another scan.
/// No writes to the TCGdex card, variant, or ownership records.
public enum MalieBallFinishArtwork {
    private static let assetRoot = "https://cdn.malie.io/file/malie-io/tcgl/cards/png/"
    private static let entries: [String: [String]] = {
        guard let url = Bundle.module.url(forResource: "malie-special-finishes-v1", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let entries = try? JSONDecoder().decode([String: [String]].self, from: data) else { return [:] }
        return entries
    }()

    public static func images(for card: CardSummary) -> CardImages? {
        guard card.sourceProvider == .tcgDex, let pattern = card.foil?.ballPattern else { return nil }
        let baseID = "\(card.setCode)-\(card.collectorNumber.numerator)"
        let localizedID = "\(baseID)_\(card.language.identifier)"
        guard card.id == localizedID || card.id.hasPrefix("\(localizedID)__"),
              let canonical = MalieReprintIndex.archetypeID(
                baseID: baseID, deckLimitID: card.identity.deckLimitID, language: card.language
              ),
              card.identity.archetypeID == nil || card.identity.archetypeID == canonical,
              let urls = entries["\(baseID)|\(card.language.identifier)|\(pattern.rawValue)"],
              urls.count == 3, let front = asset(urls[0]), let foil = asset(urls[1]), let etch = asset(urls[2])
        else { return nil }
        return CardImages(front: front, foil: foil, etch: etch)
    }

    private static func asset(_ path: String) -> URL? {
        guard path.range(of: #"^[a-z0-9-]+/[a-z0-9-]+/[a-z0-9_.-]+[.]png$"#, options: .regularExpression) != nil
        else { return nil }
        return URL(string: assetRoot + path)
    }
}
