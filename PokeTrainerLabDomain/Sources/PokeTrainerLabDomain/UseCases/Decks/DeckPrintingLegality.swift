/// Evidence for the printing actually playable in the selected deck format.
/// An otherwise rotated Pokémon requires a directly legal *mechanical* reprint.
/// Identity alone is never evidence. Explicit bans always win.
public struct DeckPrintingLegality: Sendable {
    private let format: DeckFormat
    private let bans: FormatBanList
    private let legalPokemon: [String: [PokemonCard]]
    private let resolver: ResolveCardFormatLegalityUseCase

    public init(
        format: DeckFormat, bans: FormatBanList = .empty, catalog: [PokemonCard],
        resolver: ResolveCardFormatLegalityUseCase = ResolveCardFormatLegalityUseCase()
    ) {
        self.resolver = resolver
        self.format = format
        self.bans = bans
        if format == .unlimited {
            self.legalPokemon = [:]
        } else {
            self.legalPokemon = Dictionary(grouping: catalog.lazy.filter { candidate in
                candidate.cardType == .pokemon && resolver.execute(card: candidate, format: format, banList: bans)
            }, by: \.identity.deckLimitID)
        }
    }

    public func resolve(_ card: PokemonCard) -> CardFormatLegality {
        let direct = resolver.resolve(card: card, format: format, banList: bans)
        guard direct != .legal, card.cardType == .pokemon, !bans.contains(card: card),
              legalPokemon[card.identity.deckLimitID]?.contains(where: {
                  PokemonReprintEquivalence.matches(card, $0)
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

    /// Shared by checked deck availability and owned alternatives. Exact
    /// variants retain their identity even with incomplete old catalog data.
    static func canSubstitute(_ candidate: PokemonCard, for source: PokemonCard) -> Bool {
        guard candidate.cardType == source.cardType,
              candidate.identity.deckLimitID == source.identity.deckLimitID else { return false }
        if candidate.cardType != .pokemon { return true }
        return FindCatalogPrintingsUseCase.isSamePhysicalPrinting(candidate, source)
            || PokemonReprintEquivalence.matches(source, candidate)
    }
}
