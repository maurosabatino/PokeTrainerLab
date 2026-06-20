import Foundation

/// Collector number as upstream renders it. `numeric` may be nil for promo and
/// special expansion numbers (e.g. "SWSH001", "TG01").
public struct CollectorNumber: Sendable, Hashable, Codable {
    public let full: String
    public let numerator: String
    public let denominator: String
    public let numeric: Int?

    public init(full: String, numerator: String, denominator: String, numeric: Int?) {
        self.full = full
        self.numerator = numerator
        self.denominator = denominator
        self.numeric = numeric
    }
}
