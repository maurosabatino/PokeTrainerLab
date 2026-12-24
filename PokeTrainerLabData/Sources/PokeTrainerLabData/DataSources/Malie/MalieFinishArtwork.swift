import Foundation
import PokeTrainerLabDomain

/// Localized aligned front and verified optical layers. Resolving a finish
/// never mutates catalog, prices or owned prints.
public enum MalieFinishArtwork {
    private static let assetRoot = "https://cdn.malie.io/file/malie-io/tcgl/cards/png/"

    private final class SetIndex {
        let entries: [String: [String?]]
        init(_ entries: [String: [String?]]) { self.entries = entries }
    }

    private static let indexes: NSCache<NSString, SetIndex> = {
        let cache = NSCache<NSString, SetIndex>()
        cache.countLimit = 8
        return cache
    }()

    /// Cheap predicate: do not start a resource read for a non-foil or
    /// unknown/unverified finish. Never guess from rarity.
    public static func isEligible(_ card: CardSummary) -> Bool {
        card.sourceProvider == .tcgDex && card.foil?.verifiedFinishKey != nil
    }

    public static func images(for card: CardSummary) async -> CardImages? {
        guard isEligible(card), let finish = card.foil?.verifiedFinishKey else { return nil }
        // Decode one small set index off the UI actor, even on first use.
        return await Task.detached(priority: .userInitiated) { resolve(card, finish: finish) }.value
    }

    private static func resolve(_ card: CardSummary, finish: String) -> CardImages? {
        let baseID = "\(card.setCode)-\(card.collectorNumber.numerator)"
        let localizedID = "\(baseID)_\(card.language.identifier)"
        guard card.id == localizedID || card.id.hasPrefix("\(localizedID)__"),
              let canonical = MalieReprintIndex.archetypeID(
                baseID: baseID, deckLimitID: card.identity.deckLimitID, language: card.language
              ),
              card.identity.archetypeID == nil || card.identity.archetypeID == canonical,
              let urls = index(set: card.setCode)?.entries["\(baseID)|\(card.language.identifier)|\(finish)"],
              urls.count == 3, let front = asset(urls[0]), let foil = asset(urls[1]) else { return nil }
        return CardImages(front: front, foil: foil, etch: asset(urls[2]))
    }

    private static func index(set: String) -> SetIndex? {
        guard set.range(of: #"^[a-z0-9.]+$"#, options: .regularExpression) != nil else { return nil }
        if let index = indexes.object(forKey: set as NSString) { return index }
        guard let url = Bundle.module.url(forResource: "malie-finishes-\(set)", withExtension: "json"),
              let bytes = try? Data(contentsOf: url),
              let entries = try? JSONDecoder().decode([String: [String?]].self, from: bytes)
        else { return nil }
        let cached = SetIndex(entries)
        indexes.setObject(cached, forKey: set as NSString)
        return cached
    }

    private static func asset(_ path: String?) -> URL? {
        guard let path, path.range(of: #"^[a-z0-9-]+/[a-z0-9-]+/[a-z0-9_.-]+[.]png$"#, options: .regularExpression) != nil
        else { return nil }
        return URL(string: assetRoot + path)
    }
}

private extension CardFoil {
    var verifiedFinishKey: String? {
        if let ballPattern { return ballPattern.rawValue }
        switch type.normalizedForSearch {
        case "holo", "holofoil", "holo-foil", "etched", "holo+foil-etched", "holo+foil-ace-spec": return "holo"
        // The localized detail feed has historically used both tokens
        // for the same stamped 30C holo. Match its dedicated source key.
        case "holo+stamp-30th-anniversary", "holo+stamp-30th",
             "olografica+stamp-30th-anniversary", "olografica+stamp-30th": return "anniversaryHolo"
        case "reverse", "reverse-holo", "reverse-holofoil": return "reverse"
        case "holo+foil-cosmos", "holo+foil-galaxy": return "cosmosHolo"
        case "reverse+foil-cosmos", "reverse+foil-galaxy": return "cosmosReverse"
        case "holo+foil-cracked-ice", "holo+foil-crackedice": return "iceHolo"
        case "reverse+foil-cracked-ice", "reverse+foil-crackedice": return "iceReverse"
        default: return nil
        }
    }
}
