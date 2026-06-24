import Foundation

public struct Series: Sendable, Hashable, Identifiable, Codable {
    public let id: String
    public let name: String
    public let numberOfSet: Int
    public let sortOrder: Int

    public init(id: String, name: String, numberOfSet: Int, sortOrder: Int) {
        self.id = id
        self.name = name
        self.numberOfSet = numberOfSet
        self.sortOrder = sortOrder
    }
}
