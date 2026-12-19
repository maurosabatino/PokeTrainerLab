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

    /// Cards the set is expected to contain upstream. `totalCount`
    /// includes secret rares; `recordsCount` is the official count.
    /// Either may be the only one a source provides, so the display
    /// total never drops below the larger of the two.
    public var expectedCardCount: Int {
        max(totalCount, recordsCount)
    }

    /// Branding image candidates in fallback order: localised logo,
    /// English logo, symbol. TCGDex omits the localised logo for some
    /// sets (e.g. `sv10.5b` has no Italian logo but an English one and
    /// a universal symbol), so the English logo is derived from the
    /// symbol path when only the symbol was provided. Derivation only
    /// applies to `assets.tcgdex.net` URLs; other sources keep exactly
    /// the URLs they provided.
    public var brandingURLCandidates: [URL] {
        var raw: [String?] = [logoURL]
        if let derived = Self.derivedTCGDexAsset(from: symbolURL, language: "en", kind: "logo") {
            raw.append(derived)
        }
        raw.append(symbolURL)
        if let derived = Self.derivedTCGDexAsset(from: logoURL, language: "univ", kind: "symbol") {
            raw.append(derived)
        }
        var seen: Set<URL> = []
        return raw.compactMap { $0.flatMap { URL(string: $0) } }
            .filter { seen.insert($0).inserted }
    }

    /// `https://assets.tcgdex.net/univ/sv/sv10.5b/symbol.webp` with
    /// language `en`, kind `logo` becomes
    /// `https://assets.tcgdex.net/en/sv/sv10.5b/logo.webp`.
    private static func derivedTCGDexAsset(from raw: String?, language: String, kind: String) -> String? {
        guard let raw, let url = URL(string: raw), url.host == "assets.tcgdex.net" else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count == 4 else { return nil }
        let ext = url.pathExtension.isEmpty ? "webp" : url.pathExtension
        return "https://assets.tcgdex.net/\(language)/\(parts[1])/\(parts[2])/\(kind).\(ext)"
    }
}
