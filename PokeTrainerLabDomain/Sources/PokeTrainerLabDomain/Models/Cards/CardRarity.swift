import Foundation

public struct CardRarity: Sendable, Hashable, Codable {
    public let designation: String
    public let icon: String?

    public init(designation: String, icon: String? = nil) {
        self.designation = designation
        self.icon = icon
    }
}
