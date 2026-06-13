import Foundation

enum MalieSetMapper {
    static func map(
        _ dto: MalieSetIndexEntryDTO,
        language: CardLanguage
    ) -> CardSet {
        let code = extractSetCode(
            from: dto.path,
            language: language
        )

        return CardSet(
            id: "\(code)_\(language.identifier)",
            code: code,
            name: sanitizeDisplayName(dto.name),
            abbreviation: dto.abbr,
            language: language,
            recordsCount: dto.num,
            resourcePath: dto.path,
            hash: dto.hash,
            logoURL: nil,
            seriesID: "",
            sortOrder: 0
        )
    }

    private static func extractSetCode(
        from path: String,
        language: CardLanguage
    ) -> String {
        let fileName = URL(fileURLWithPath: path)
            .deletingPathExtension()
            .lastPathComponent

        let languageSuffix = ".\(language.identifier)"

        guard fileName.hasSuffix(languageSuffix) else {
            return fileName
        }

        return String(fileName.dropLast(languageSuffix.count))
    }

    private static func sanitizeDisplayName(_ name: String) -> String {
        name
            .replacingOccurrences(of: "<i>", with: "")
            .replacingOccurrences(of: "</i>", with: "")
            .replacingOccurrences(of: "<em>", with: "")
            .replacingOccurrences(of: "</em>", with: "")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
