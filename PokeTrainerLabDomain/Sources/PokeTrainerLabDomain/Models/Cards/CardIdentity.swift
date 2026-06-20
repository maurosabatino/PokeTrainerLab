import Foundation

/// Identity bundle distinguishing the three levels of card identity used across
/// the app. Confusing them is the cause of several historical bugs — see the
/// CODE_AUDIT for the §5.1 deck-limit fiasco.
public struct CardIdentity: Sendable, Hashable, Codable {
    /// Physical-printing identifier — distinguishes foils, reverse-holo, etc.
    /// Used for ownership rows and image URLs.
    public let variantID: String
    /// Groups equivalent printings of the same card across sets/printings.
    public let functionalCardID: String
    /// Used by deck copy-limit validation. Derived from canonical English name.
    public let deckLimitID: String
    /// Stable key for grouping by localised name.
    public let localizedNameKey: String
    /// Upstream archetype id when available.
    public let archetypeID: String?

    public init(
        variantID: String,
        functionalCardID: String,
        deckLimitID: String,
        localizedNameKey: String,
        archetypeID: String? = nil
    ) {
        self.variantID = variantID
        self.functionalCardID = functionalCardID
        self.deckLimitID = deckLimitID
        self.localizedNameKey = localizedNameKey
        self.archetypeID = archetypeID
    }
}
