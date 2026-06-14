import Foundation

extension URL {
    // Accepts only string literals — StaticString guarantees compile-time origin.
    // preconditionFailure is stripped in release builds; unreachable for valid literals.
    init(staticString: StaticString) {
        guard let url = URL(string: "\(staticString)") else {
            preconditionFailure("Invalid static URL: \(staticString)")
        }
        self = url
    }
}
