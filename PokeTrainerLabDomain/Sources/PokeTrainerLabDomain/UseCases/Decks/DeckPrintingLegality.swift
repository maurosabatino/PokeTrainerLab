/// Evidence for the printing actually playable in the selected deck format.
/// An otherwise rotated printing requires a directly legal *mechanical* reprint.
/// Identity alone is never evidence. Explicit bans always win.
public struct DeckPrintingLegality: Sendable {
    private let format: DeckFormat
    private let bans: FormatBanList
    private let legalPrintings: [CardReprintEquivalence.LookupKey: [PokemonCard]]
    private let resolver: ResolveCardFormatLegalityUseCase
    private let languagePolicy: DeckLanguagePolicy

    public init(
        format: DeckFormat,
        bans: FormatBanList = .empty,
        catalog: [PokemonCard],
        resolver: ResolveCardFormatLegalityUseCase = ResolveCardFormatLegalityUseCase(),
        languagePolicy: DeckLanguagePolicy = .europe
    ) {
        self.resolver = resolver
        self.format = format
        self.bans = bans
        self.languagePolicy = languagePolicy
        
        if format == .unlimited {
            self.legalPrintings = [:]
        } else {
            var index: [CardReprintEquivalence.LookupKey: [PokemonCard]] = [:]
            for card in catalog where languagePolicy.allows(card.language) && card.energyDetails?.kind != .basic && card.cardType != .unknown
                && resolver.execute(card: card, format: format, banList: bans) {
                for key in CardReprintEquivalence.lookupKeys(for: card) {
                    index[key, default: []].append(card)
                }
            }
            legalPrintings = index
        }
    }

    public func resolve(_ card: PokemonCard) -> CardFormatLegality {
        guard languagePolicy.allows(card.language) else { return .illegal }
        let direct = resolver.resolve(card: card, format: format, banList: bans)
        guard direct != .legal, !bans.contains(card: card),
              CardReprintEquivalence.lookupKeys(for: card).contains(where: { key in
                  legalPrintings[key]?.contains { CardReprintEquivalence.matches(card, $0) } == true
              }) else { return direct }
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
        candidate.language.isInternationalDeckLanguage
            && (FindCatalogPrintingsUseCase.isSamePhysicalPrinting(candidate, source)
                || CardReprintEquivalence.matches(source, candidate))
    }
}
