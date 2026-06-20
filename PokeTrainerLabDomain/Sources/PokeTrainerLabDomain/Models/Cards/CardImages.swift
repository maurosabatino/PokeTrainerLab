import Foundation

public struct CardImages: Sendable, Hashable, Codable {
    public let front: URL?
    public let foil: URL?
    public let etch: URL?

    public init(front: URL?, foil: URL? = nil, etch: URL? = nil) {
        self.front = front
        self.foil = foil
        self.etch = etch
    }
}
