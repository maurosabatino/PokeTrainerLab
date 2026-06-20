import Foundation

public struct Series: Sendable, Hashable, Identifiable, Codable {
    public let id: String
    public let name: String
    public let sortOrder: Int

    public init(id: String, name: String, sortOrder: Int) {
        self.id = id
        self.name = name
        self.sortOrder = sortOrder
    }
}
