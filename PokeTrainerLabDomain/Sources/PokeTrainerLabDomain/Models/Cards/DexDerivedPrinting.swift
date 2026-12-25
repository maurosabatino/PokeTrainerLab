import Foundation

/// User-specific Dex import evidence, never a public catalog record.
/// The identifier encodes the exact base printing plus lower-cased UTF-8
/// finish label. Both platforms can reconstruct it without a private CSV
/// or a hand-maintained mapping.
public struct DexDerivedPrinting: Sendable, Equatable {
    public let baseID: String
    public let finish: String

    public init?(variantID: String) {
        guard let separator = variantID.range(of: "__dex_", options: .backwards) else { return nil }
        let base = String(variantID[..<separator.lowerBound])
        let hex = String(variantID[separator.upperBound...])
        guard !base.isEmpty, !base.contains("__dex_"), !hex.isEmpty, hex.count <= 400,
              hex.count.isMultiple(of: 2), hex == hex.lowercased(),
              hex.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { return nil }
        let chars = Array(hex)
        let bytes = stride(from: 0, to: chars.count, by: 2).compactMap {
            UInt8(String(chars[$0...$0+1]), radix: 16)
        }
        guard bytes.count == chars.count / 2, let label = String(bytes: bytes, encoding: .utf8),
              !label.isEmpty, label == label.lowercased(),
              !label.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else { return nil }
        baseID = base
        finish = label
    }

    /// Keep the legacy identifier stable: decoding must reproduce exactly
    /// the variantID already referenced by a user's ownership record.
    public static func identifier(baseID: String, finish: String) -> String {
        baseID + "__dex_" + finish.lowercased().utf8.map { String(format: "%02x", $0) }.joined()
    }

    public func materialize(from base: PokemonCard) -> PokemonCard? {
        guard base.id == baseID, base.identity.variantID == baseID,
              !base.id.contains("__dex_") else { return nil }
        return Self.make(from: base, finish: finish)
    }

    public static func make(from base: PokemonCard, finish: String) -> PokemonCard {
        let id = identifier(baseID: base.id, finish: finish)
        let identity = base.identity
        return PokemonCard(
            id: id,
            identity: CardIdentity(
                variantID: id, functionalCardID: identity.functionalCardID, deckLimitID: identity.deckLimitID,
                localizedNameKey: identity.localizedNameKey, archetypeID: identity.archetypeID
            ),
            name: base.name, cardType: base.cardType, language: base.language,
            setCode: base.setCode, setAbbreviation: base.setAbbreviation, setIcon: base.setIcon,
            regulationMark: base.regulationMark, collectorNumber: base.collectorNumber, rarity: base.rarity,
            illustrator: base.illustrator,
            foil: CardFoil(type: finish, mask: finish.lowercased() == "reverse holo" ? "reverse" : nil),
            ruleIdentity: base.ruleIdentity, sourceMetadata: base.sourceMetadata,
            // A Dex label is evidence of ownership, not a verified optical
            // material. Keep the aligned scan but do NOT borrow foil layers.
            images: CardImages(front: base.images.front, artworkLanguage: base.images.artworkLanguage,
                               englishFallback: base.images.englishFallback),
            pokemonDetails: base.pokemonDetails, trainerDetails: base.trainerDetails,
            energyDetails: base.energyDetails, rules: base.rules
        )
    }
}
