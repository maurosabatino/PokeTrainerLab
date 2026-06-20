import Foundation

extension URL {
    // Accepts only string literals — StaticString guarantees compile-time origin.
    // preconditionFailure unreachable for valid static literals.
    init(staticString: StaticString) {
        guard let url = URL(string: "\(staticString)") else {
            preconditionFailure("Invalid static URL: \(staticString)")
        }
        self = url
    }
}
