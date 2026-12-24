import Foundation
import PokeTrainerLabDomain

/// Exact correction of a legacy generic reverse, not a new identity. The
/// source provenance and product IDs are bundled per set and validated with
/// the same archive checksums as the public catalog.
struct PrintingFinishCorrectionShard: Decodable, Sendable {
    struct Correction: Decodable, Sendable {
        let providerCardID: String
        let fromType: String
        let toType: String
        let mask: String
        let providerVariantID: String
        let providerProducts: [String: [Int]]
        let publicProducts: [String: [Int]]
        let publicVariantID: String
        let evidence: String

        var foil: CardFoil { CardFoil(type: toType, mask: mask) }

        func matchesExplicit(_ raw: String) -> Bool {
            if raw == toType { return true }
            // Explicit standard-size pattern aliases differ only in separator
            // spelling. Additional stamp/edition/size components never match.
            let tokens = raw.normalizedForSearch.split(separator: "+")
            guard tokens.count == 2, tokens.first == "reverse" else { return false }
            if let pattern = CardFoil(type: raw, mask: mask).ballPattern {
                return pattern == foil.ballPattern
            }
            guard tokens[1].hasPrefix("foil-") else { return false }
            return raw.normalizedForSearch.replacingOccurrences(of: "-", with: "") == toType.replacingOccurrences(of: "-", with: "")
        }
    }
    let schemaVersion: Int
    let language: String
    let setCode: String
    let entries: [String: Correction]

    static func decode(from archive: CatalogArchive, entry: CatalogArchive.Artwork.Entry) throws -> Self {
        let shard = try JSONDecoder().decode(Self.self, from: archive.data(entry.file))
        let allowed = Set(["reverse+foil-pokeball", "reverse+foil-masterball", "reverse+foil-friendball",
                           "reverse+foil-duskball", "reverse+foil-quickball", "reverse+foil-loveball", "reverse+foil-energy"])
        guard shard.schemaVersion == 1, shard.language == entry.language, shard.setCode == entry.code,
              shard.entries.count == entry.entryCount, shard.language == CardLanguage.japanese.identifier,
              shard.entries.allSatisfy({ key, correction in
                  key == "\(correction.providerCardID)_\(shard.language)__reverse"
                      && correction.providerCardID.hasPrefix(shard.setCode + "-")
                      && correction.fromType == "reverse" && correction.mask == "reverse" && allowed.contains(correction.toType)
                      && !correction.providerVariantID.isEmpty && !correction.publicVariantID.isEmpty
                      && !correction.providerProducts.isEmpty && !correction.publicProducts.isEmpty
                      && correction.providerProducts.values.allSatisfy { !$0.isEmpty && $0.allSatisfy { $0 > 0 } }
                      && correction.publicProducts.values.allSatisfy { !$0.isEmpty && $0.allSatisfy { $0 > 0 } }
                      && ["same_marketplace_product", "unique_complement_with_other_products_matched"].contains(correction.evidence)
              }) else { throw CatalogResourceIntegrityError("Invalid printing correction shard") }
        return shard
    }
}

/// Lookup is lazy and thread safe. The correction only changes rendering and
/// finish classification; existing variant IDs, marketplace IDs, ownership and
/// gameplay are retained. The same rule is used for warm DB rows and imports.
final class PrintingFinishCorrections: @unchecked Sendable {
    private final class Box: NSObject {
        let value: PrintingFinishCorrectionShard
        init(_ value: PrintingFinishCorrectionShard) { self.value = value }
    }
    static let shared = PrintingFinishCorrections()
    private let cache = NSCache<NSString, Box>()
    private let lock = NSLock()
    private init() { cache.countLimit = 32; cache.totalCostLimit = 2 * 1024 * 1024 }

    func entry(language: CardLanguage, setCode: String, variantID: String) -> PrintingFinishCorrectionShard.Correction? {
        guard language == .japanese, let archive = try? CatalogArchive.bundled(),
              let entry = archive.printingCorrectionEntry(language: language.identifier, code: setCode) else { return nil }
        let key = entry.file.path as NSString
        if let hit = cache.object(forKey: key) { return hit.value.entries[variantID] }
        lock.lock(); defer { lock.unlock() }
        if let hit = cache.object(forKey: key) { return hit.value.entries[variantID] }
        guard let decoded = try? PrintingFinishCorrectionShard.decode(from: archive, entry: entry) else { return nil }
        cache.setObject(Box(decoded), forKey: key, cost: entry.file.size)
        return decoded.entries[variantID]
    }

    func foil(_ original: CardFoil?, provider: CardSourceProvider?, language: CardLanguage,
              setCode: String, variantID: String) -> CardFoil? {
        guard provider == .tcgDex, let original, original.mask == "reverse",
              let correction = entry(language: language, setCode: setCode, variantID: variantID),
              original.type == correction.fromType || correction.matchesExplicit(original.type) else { return original }
        return correction.foil
    }
}
