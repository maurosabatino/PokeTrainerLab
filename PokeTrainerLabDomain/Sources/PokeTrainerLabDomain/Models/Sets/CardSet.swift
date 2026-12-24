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
    public let verifiedBrandingURLs: [URL]?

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
        sortOrder: Int,
        verifiedBrandingURLs: [URL]? = nil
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
        self.verifiedBrandingURLs = verifiedBrandingURLs
    }

    /// Cards the set is expected to contain upstream. `totalCount`
    /// includes secret rares; `recordsCount` is the official count.
    /// Either may be the only one a source provides, so the display
    /// total never drops below the larger of the two.
    public var expectedCardCount: Int {
        max(totalCount, recordsCount)
    }

    /// Subsets TCGDex ships without any logo/symbol of their own
    /// (verified 2026-12-19: no asset in it/en/fr/de/es/pt/univ,
    /// webp/png/jpg); they inherit the parent set's branding.
    private static let parentSetCode: [String: String] = [
        "swsh9tg": "swsh9", "swsh10tg": "swsh10", "swsh11tg": "swsh11",
        "swsh12tg": "swsh12", "swsh12.5gg": "swsh12.5",
        "cel25cc": "cel25", "swsh4.5sv": "swsh4.5", "30th-c": "30th"
    ]

    /// Series segment in the asset path when it cannot be read off
    /// the set code (`30th` lives under `me`, `cel25` under `swsh`).
    private static let assetSeriesOverride: [String: String] = [
        "cel25": "swsh", "cel25cc": "swsh", "30th": "me",
        "30th-c": "me", "mee": "me", "mep": "me"
    ]

    /// Sets whose upstream branding is incomplete: their asset may
    /// exist only as PNG (`30th` logo/symbol are PNG-only in every
    /// language; `me06` has none yet), so PNG variants join the
    /// chain. The mapper also marks future such sets by deriving
    /// `.png` URLs when upstream provides neither logo nor symbol.
    private static let pngFallbackCodes: Set<String> = [
        "30th", "me06", "mee", "mep"
    ]

    /// Publisher product artwork, not a standalone title wordmark. For
    /// these Japanese sets TCGDex supplies no logo. Use exact packaging
    /// rather than an English set logo or identical series branding.
    public var officialJapanesePackageURL: URL? {
        guard language == .japanese else { return nil }
        let source: String
        switch code.uppercased() {
        case "M5": source = "https://www.pokemon-card.com/ex/m5/assets/images/product_pack-fid5o1xq.png"
        case "M6": source = "https://www.pokemon-card.com/ex/m6/assets/images/product_pack-f5i4dgqs.png"
        case "M6A": source = "https://www.30th.pokemon-card.com/images/m6a/m6a_pillow_4f272152.webp"
        case "MF": source = "https://www.30th.pokemon-card.com/images/mf/thumb_16471c73.webp"
        default: return nil
        }
        return URL(string: source)
    }

    /// Branding image candidates in fallback order: own localised
    /// logo, English logo, universal symbol; PNG variants of the
    /// same when branding is incomplete (see `pngFallbackCodes`);
    /// then the same chain for the parent set of a subset (Trainer
    /// Gallery `swsh9tg`…`swsh12tg`, Galarian Gallery
    /// `swsh12.5gg`, `cel25cc`, `swsh4.5sv`, `30th-c`). TCGDex omits
    /// the localised logo for some sets (e.g. `sv10.5b`), so every
    /// step is derived from the asset path, not just the stored
    /// URLs. Derivation only applies to `assets.tcgdex.net` URLs
    /// (or the known codes above); other sources keep exactly the
    /// URLs they provided. Failures are not cached by the image
    /// layer, so a candidate hooks up the day the asset appears.
    public var brandingURLCandidates: [URL] {
        var seen = Set<URL>()
        return ((verifiedBrandingURLs ?? []) + derivedBrandingURLCandidates).filter { seen.insert($0).inserted }
    }

    private var derivedBrandingURLCandidates: [URL] {
        let stored = [logoURL, symbolURL].compactMap { $0 }
        let package = [officialJapanesePackageURL?.absoluteString].compactMap { $0 }
        let parsed = stored.compactMap(Self.parseTCGDexAsset)
        let knownCode = Self.parentSetCode[code] != nil
            || Self.assetSeriesOverride[code] != nil
            || Self.pngFallbackCodes.contains(code)
        guard let first = parsed.first ?? (knownCode ? Self.syntheticAsset(code: code) : nil) else {
            // No own branding upstream (SVP/sve promos and energy):
            // one series-level logo instead of an empty placeholder.
            // Japanese sets are excluded: the same series logo on
            // every JP tile made them indistinguishable, so the UI
            // renders a typographic code+symbol tile for them.
            guard language != .japanese else {
                return Self.deduplicated(stored + package)
            }
            return Self.deduplicated(stored + [Self.seriesLogoURL(seriesID: seriesID)].compactMap { $0 })
        }
        let ownCode = first.setCode
        let series = Self.assetSeriesOverride[ownCode] ?? first.series
        let localised = Self.localisedSegment(
            storedLogo: parsed.first { $0.kind == "logo" }, language: language
        )
        let wantsPNG = Self.pngFallbackCodes.contains(ownCode)
            || Self.pngFallbackCodes.contains(code)
            || Self.parentSetCode[ownCode] != nil
            || parsed.contains { $0.ext == "png" }
        var raw: [String] = []
        for setCode in [ownCode, Self.parentSetCode[ownCode]].compactMap({ $0 }) {
            raw += Self.assetChain(series: series, setCode: setCode, localised: localised, ext: "webp")
            if wantsPNG {
                raw += Self.assetChain(series: series, setCode: setCode, localised: localised, ext: "png")
            }
        }
        // Keep a stored URL the derivation did not reproduce (odd
        // but valid upstream path), unless its series segment is
        // the wrong one a list-fallback mapping derived (`30th`).
        raw += stored.filter { url in
            guard let asset = Self.parseTCGDexAsset(url) else { return false }
            return asset.series == series && asset.setCode == ownCode
        }
        // Try the publisher's matching-language mark before falling
        // back to generic branding, but let a future localized TCGDex upload win.
        if let officialLogo = Self.officialLogoURL(setCode: ownCode, language: localised) {
            let localizedLogos = ["webp", "png"].map {
                "https://assets.tcgdex.net/\(localised)/\(series)/\(ownCode)/logo.\($0)"
            }
            raw = localizedLogos + [officialLogo] + raw
        }
        // Last resort: series logo (e.g. `me06` Dominio Delta has no
        // TCGDex asset yet). Never for
        // Japanese sets: identical series logos, see above.
        if language != .japanese,
           let seriesLogo = Self.seriesLogoURL(seriesID: seriesID) {
            raw.append(seriesLogo)
        }
        return Self.deduplicated(raw + package)
    }

    /// The Italian publisher press release supplies the original transparent
    /// Dominio Delta mark while the TCGDex Italian/English logo and universal
    /// symbol are still missing. Use its published 240 px rendition.
    /// https://pokemon.gamespress.com/it/AVVISO-STAMPA-la-nuova-espansione-del-Gioco-di-Carte-Collezionabili-Po
    private static func officialLogoURL(setCode: String, language: String) -> String? {
        guard setCode == "me06", language == "it" else { return nil }
        return "https://imgeucdn.gamespress.com/cdn/files/Pokemon/2026/08/201050-d89d4c9f/Pokemon_TCG_Mega_Evolution%E2%80%94Delta_Reign_Logo_IT.png" +
            "?w=240&mode=max&otf=y&quality=90&format=png&bgcolor=transparent&sky=" +
            "2e02d47484119cf202ef9179be0d2fc29f714dea8a9634fa6fbf82d3f9c021ff"
    }

    /// Base-set logo of the series, used only after own logo/symbol
    /// and parent-set candidates. Keys cover international series
    /// ids (`sv`, `me`, `swsh`…) and Japanese ones (`SV`, `S`, `M`…).
    private static func seriesLogoURL(seriesID: String) -> String? {
        let asset: String? = switch seriesID.lowercased() {
        case "sv": "sv/sv01"
        case "me", "m": "me/me01"
        case "swsh", "s": "swsh/swsh1"
        case "sm": "sm/sm1"
        case "xy", "xyb": "xy/xy1"
        case "bw": "bw/bw1"
        case "l", "hgss": "hgss/hgss1"
        case "pl": "pl/pl1"
        case "dp": "dp/dp1"
        case "pcg", "adv", "ex": "ex/ex1"
        case "e", "ecard": "ecard/ecard1"
        case "neo": "neo/neo1"
        case "pmcg", "vs", "web", "base", "gym": "base/base1"
        case "pop": "pop/pop1"
        case "col": "col/col1"
        case "lc": "lc/lc"
        default: nil
        }
        return asset.map { "https://assets.tcgdex.net/en/\($0)/logo.webp" }
    }

    private struct TCGDexAsset {
        let language: String
        let series: String
        let setCode: String
        let kind: String
        let ext: String
    }

    private static func syntheticAsset(code: String) -> TCGDexAsset {
        TCGDexAsset(
            language: "en", series: assetSeriesOverride[code] ?? code,
            setCode: code, kind: "logo", ext: "webp"
        )
    }

    /// `https://assets.tcgdex.net/univ/sv/sv10.5b/symbol.webp`
    /// parses to language `univ`, series `sv`, set `sv10.5b`.
    private static func parseTCGDexAsset(_ raw: String) -> TCGDexAsset? {
        guard let url = URL(string: raw), url.host == "assets.tcgdex.net" else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count == 4 else { return nil }
        let kind = (parts[3] as NSString).deletingPathExtension
        let ext = url.pathExtension.isEmpty ? "webp" : url.pathExtension
        return TCGDexAsset(
            language: parts[0], series: parts[1], setCode: parts[2], kind: kind, ext: ext
        )
    }

    /// Asset language segment for this set's language. A stored
    /// non-English logo segment wins (`es-mx`); otherwise the
    /// language prefix (`it-IT` -> `it`), because a stored English
    /// logo may just be the mapper's derived fallback.
    private static func localisedSegment(storedLogo: TCGDexAsset?, language: CardLanguage) -> String {
        if let storedLogo, storedLogo.language != "en" {
            return storedLogo.language
        }
        let prefix = language.identifier.split(separator: "-").first.map(String.init)?.lowercased()
        return prefix.flatMap { $0.isEmpty || $0 == "unknown" ? nil : $0 } ?? "en"
    }

    private static func assetChain(
        series: String, setCode: String, localised: String, ext: String
    ) -> [String] {
        [
            "https://assets.tcgdex.net/\(localised)/\(series)/\(setCode)/logo.\(ext)",
            "https://assets.tcgdex.net/en/\(series)/\(setCode)/logo.\(ext)",
            "https://assets.tcgdex.net/univ/\(series)/\(setCode)/symbol.\(ext)"
        ]
    }

    private static func deduplicated(_ raw: [String]) -> [URL] {
        var seen: Set<URL> = []
        return raw.compactMap { URL(string: $0) }.filter { seen.insert($0).inserted }
    }
}
