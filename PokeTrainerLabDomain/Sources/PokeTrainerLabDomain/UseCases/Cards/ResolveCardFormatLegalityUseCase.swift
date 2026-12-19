import Foundation

/// Single source of truth for format legality of one card, shared by deck
/// validation, rotation detection and the Search format filter so the
/// three can never drift apart.
///
/// Coverage, with the data the model actually carries:
/// - Basic Energy is legal in every format, whatever its mark.
/// - A card on the injected `FormatBanList` for that format is illegal
///   (Unlimited ignores bans). The list comes from the user's validated
///   import; with nothing imported it is empty.
/// - Standard: regulation mark in `DeckFormat.standardLegalMarks` is
///   legal, any other mark is illegal, and a missing mark is `unknown`
///   (an old printing of a reprinted card may be legal; the printing
///   alone cannot prove it).
/// - Expanded: mark in `DeckFormat.expandedLegalMarks` is legal; a
///   missing mark falls back to the set era (Black & White onward is
///   legal, earlier sets are illegal, unrecognised set codes are
///   `unknown`); an unlisted mark is `unknown` until the mark lists are
///   updated for a newly announced mark.
/// - Unlimited: everything is legal.
public struct ResolveCardFormatLegalityUseCase: Sendable {
    public init() {}

    public func resolve(
        card: PokemonCard,
        format: DeckFormat,
        banList: FormatBanList = .empty
    ) -> CardFormatLegality {
        if format == .unlimited {
            return .legal
        }
        if banList.contains(card: card) {
            return .illegal
        }
        if card.energyDetails?.kind == .basic {
            return .legal
        }
        let mark = card.regulationMark?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        switch format {
        case .standard:
            if DeckFormat.standardLegalMarks.contains(mark) { return .legal }
            return mark.isEmpty ? .unknown : .illegal
        case .expanded:
            return expandedLegality(card: card, mark: mark)
        case .unlimited:
            return .legal
        }
    }

    /// Proven-legal check for filters: `unknown` is not legal here, so a
    /// card only appears under a format filter when legality is proven.
    public func execute(
        card: PokemonCard,
        format: DeckFormat,
        banList: FormatBanList = .empty
    ) -> Bool {
        resolve(card: card, format: format, banList: banList) == .legal
    }

    /// Whether deck validation should flag the card. Expanded flags only
    /// proven-illegal cards; Standard also flags `unknown`, because every
    /// proven-legal Standard printing carries a current mark (or is Basic
    /// Energy), so an unmarked printing needs the player's attention
    /// rather than a silent pass.
    public func isFlaggedInDeckValidation(
        card: PokemonCard,
        format: DeckFormat,
        banList: FormatBanList = .empty
    ) -> Bool {
        switch resolve(card: card, format: format, banList: banList) {
        case .legal:
            return false
        case .illegal:
            return true
        case .unknown:
            return format == .standard
        }
    }

    private func expandedLegality(card: PokemonCard, mark: String) -> CardFormatLegality {
        if DeckFormat.expandedLegalMarks.contains(mark) {
            return .legal
        }
        guard mark.isEmpty else { return .unknown }
        let setCode = card.setCode.lowercased()
        if DeckFormat.expandedEraSetCodePrefixes.contains(where: setCode.hasPrefix) {
            return .legal
        }
        if DeckFormat.preExpandedSetCodePrefixes.contains(where: setCode.hasPrefix) {
            return .illegal
        }
        return .unknown
    }
}
