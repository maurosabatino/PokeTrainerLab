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

    /// Deterministic natural ordering for numeric, prefixed and special numbers.
    /// A legacy row may omit `numeric`, so use the printed numerator itself.
    /// POSIX locale prevents the user's UI language from reordering the binder.
    public func precedes(_ other: CollectorNumber) -> Bool {
        let a = numerator.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = other.numerator.trimmingCharacters(in: .whitespacesAndNewlines)
        let aNumeric = !a.isEmpty && a.utf8.allSatisfy { (48...57).contains($0) }
        let bNumeric = !b.isEmpty && b.utf8.allSatisfy { (48...57).contains($0) }
        if aNumeric != bNumeric { return aNumeric }
        let order = a.compare(b, options: [.caseInsensitive, .numeric], locale: Locale(identifier: "en_US_POSIX"))
        if order != .orderedSame { return order == .orderedAscending }
        return full < other.full
    }

}
