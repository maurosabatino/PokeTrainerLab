import Foundation

public struct CardSet: Sendable, Hashable, Identifiable, Codable {
    public let id: String
    public let code: String
    public let name: String
    public let abbreviation: String
    public let language: CardLanguage
    /// Official (non-secret) card count — used for master-set calculations.
    public let recordsCount: Int
    /// Total card count including secret rares and promos.
    public let totalCount: Int
    public let releaseDate: String?
    public let legalStandard: Bool
    public let legalExpanded: Bool
    public let resourcePath: String
    public let hash: String
    public let logoURL: String?
    public let symbolURL: String?
    public let seriesID: String
    public let sortOrder: Int

    public init(
        id: String,
        code: String,
        name: String,
        abbreviation: String,
        language: CardLanguage,
        recordsCount: Int,
        totalCount: Int = 0,
        releaseDate: String? = nil,
        legalStandard: Bool = false,
        legalExpanded: Bool = false,
        resourcePath: String = "",
        hash: String = "",
        logoURL: String? = nil,
        symbolURL: String? = nil,
        seriesID: String,
        sortOrder: Int
    ) {
        self.id = id
        self.code = code
        self.name = name
        self.abbreviation = abbreviation
        self.language = language
        self.recordsCount = recordsCount
        self.totalCount = totalCount
        self.releaseDate = releaseDate
        self.legalStandard = legalStandard
        self.legalExpanded = legalExpanded
        self.resourcePath = resourcePath
        self.hash = hash
        self.logoURL = logoURL
        self.symbolURL = symbolURL
        self.seriesID = seriesID
        self.sortOrder = sortOrder
    }
}
