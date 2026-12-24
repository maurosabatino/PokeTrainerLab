/// Preserves the absolute tolerance of XCTest's former accuracy assertions.
func isApproximatelyEqual<T: FloatingPoint>(_ lhs: T, _ rhs: T, accuracy: T) -> Bool {
    lhs == rhs || abs(lhs - rhs) <= accuracy
}
