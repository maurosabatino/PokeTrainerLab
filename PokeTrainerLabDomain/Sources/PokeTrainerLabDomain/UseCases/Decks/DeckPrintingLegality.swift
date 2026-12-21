/// Evidence for the printing actually playable in the selected deck format.
/// An otherwise rotated printing requires a directly legal *mechanical* reprint.
/// Identity alone is never evidence. Explicit bans always win.
public struct DeckPrintingLegality: Sendable {
    private let format: DeckFormat
    private let bans: FormatBanList
    private let legalPrintings: [String: [PokemonCard]]
    private let resolver: ResolveCardFormatLegalityUseCase

    public init(
        format: DeckFormat, bans: FormatBanList = .empty, catalog: [PokemonCard],
        resolver: ResolveCardFormatLegalityUseCase = ResolveCardFormatLegalityUseCase()
    ) {
        self.resolver = resolver
        self.format = format
        self.bans = bans
        if format == .unlimited {
            self.legalPrintings = [:]
        } else {
            self.legalPrintings = Dictionary(grouping: catalog.lazy.filter { candidate in
                candidate.energyDetails?.kind != .basic && candidate.cardType != .unknown
                    && resolver.execute(card: candidate, format: format, banList: bans)
            }, by: \.identity.deckLimitID)
        }
    }

    public func resolve(_ card: PokemonCard) -> CardFormatLegality {
        let direct = resolver.resolve(card: card, format: format, banList: bans)
        guard direct != .legal, !bans.contains(card: card),
              legalPrintings[card.identity.deckLimitID]?.contains(where: {
                  Self.verifiedReprint(card, $0)
              }) == true else { return direct }
        return .legal
    }

    public func isLegal(_ card: PokemonCard) -> Bool { resolve(card) == .legal }

    public func isFlagged(_ card: PokemonCard) -> Bool {
        switch resolve(card) {
        case .legal: false
        case .illegal: true
        case .unknown: format == .standard
        }
    }

    /// The official reprint rule requires the same mechanics, not only
    /// the name. For Trainer/Special Energy, exact localized effect
    /// text is affirmative evidence; missing text or errata need a
    /// separate verified mapping rather than automatic promotion.
    private static func verifiedReprint(_ card: PokemonCard, _ other: PokemonCard) -> Bool {
        guard card.cardType == other.cardType, card.language == other.language else { return false }
        switch card.cardType {
        case .pokemon:
            return PokemonReprintEquivalence.matches(card, other)
        case .trainer:
            guard let subtype = card.trainerDetails?.subtype, subtype != .unknown,
                  subtype == other.trainerDetails?.subtype else { return false }
        case .energy:
            guard card.energyDetails?.kind == .special, other.energyDetails?.kind == .special else { return false }
        default:
            return false
        }
        guard let effect = verifiedEffects(of: card) else { return false }
        return effect == verifiedEffects(of: other)
    }

    private static func verifiedEffects(of card: PokemonCard) -> [String]? {
        let effects = card.rules.compactMap { rule -> String? in
            guard case let .textBox(box) = rule, box.kind == "effect",
                  let text = box.text else { return nil }
            let normalized = text.normalizedForSearch.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            return normalized.isEmpty ? nil : normalized
        }
        guard !effects.isEmpty, effects.count == card.rules.count else { return nil }
        return effects.sorted()
    }

    /// Shared by checked deck availability and owned alternatives. Exact
    /// variants retain their identity even with incomplete old catalog data.
    static func canSubstitute(_ candidate: PokemonCard, for source: PokemonCard) -> Bool {
        guard candidate.cardType == source.cardType,
              candidate.identity.deckLimitID == source.identity.deckLimitID else { return false }
        return FindCatalogPrintingsUseCase.isSamePhysicalPrinting(candidate, source)
            || verifiedReprint(source, candidate)
    }
}
