import Foundation

/// Overflow-safe integer addition for counts that ultimately come from
/// imported or synced data (backup quantities, ownership copies, deck
/// lists). A hostile or corrupted value must saturate, never trap the app
/// with an arithmetic overflow in a computed property.
public extension Int {
    func saturatedAdding(_ other: Int) -> Int {
        let (result, overflow) = addingReportingOverflow(other)
        guard overflow else { return result }
        return other >= 0 ? Int.max : Int.min
    }

    func saturatedSubtracting(_ other: Int) -> Int {
        let (result, overflow) = subtractingReportingOverflow(other)
        guard overflow else { return result }
        return other >= 0 ? Int.min : Int.max
    }

    /// Sum that saturates instead of trapping; empty sequences sum to 0.
    static func saturatedSum<S: Sequence>(_ values: S) -> Int where S.Element == Int {
        values.reduce(0) { $0.saturatedAdding($1) }
    }
}
