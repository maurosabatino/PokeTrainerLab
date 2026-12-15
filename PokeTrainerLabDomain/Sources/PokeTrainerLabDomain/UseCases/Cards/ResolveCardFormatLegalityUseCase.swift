import Foundation

/// Single source of truth for mark-based format legality of one card,
/// shared by deck validation, rotation detection and the Search format
/// filter so the three can never drift apart.
///
/// Rules (identical to the checks previously inlined in
/// `ValidateDeckUseCase` / `DetectDeckRotationUseCase`):
/// - Basic Energy is legal in every format, whatever its mark.
/// - Standard: regulation mark in `DeckFormat.standardLegalMarks`.
/// - Expanded: regulation mark in `DeckFormat.expandedLegalMarks`.
///   A missing or unknown mark is *not* proven legal: pre-regulation-mark
///   printings and unrecognised marks return `false` here and stay visible
///   only under the "all cards" filter. Ban lists are not modelled yet,
///   so this is regulation-mark legality, not a full legality guarantee.
/// - Unlimited: everything is legal.
public struct ResolveCardFormatLegalityUseCase: Sendable {
    public init() {}

    public func execute(card: PokemonCard, format: DeckFormat) -> Bool {
        if card.energyDetails?.kind == .basic {
            return true
        }
        switch format {
        case .standard:
            return DeckFormat.standardLegalMarks.contains(card.regulationMark ?? "")
        case .expanded:
            return DeckFormat.expandedLegalMarks.contains(card.regulationMark ?? "")
        case .unlimited:
            return true
        }
    }
}
