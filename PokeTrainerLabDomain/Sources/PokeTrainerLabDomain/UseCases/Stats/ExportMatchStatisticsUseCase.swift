import Foundation

/// Builds exportable statistics rows (CSV and, in the app layer, PDF) from
/// the same aggregates the competition screen shows. Every row carries its
/// sample size and Wilson interval so an exported percentage never travels
/// without its uncertainty.
public struct ExportMatchStatisticsUseCase: Sendable {
    /// Which slice a row describes. Raw values are the stable CSV scope.
    public enum Scope: String, Sendable, Hashable, Codable {
        case variant
        case deck
        case global
        case opponentArchetype
        case event
        case goingFirst
        case goingSecond
    }

    public struct Row: Sendable, Hashable {
        public let scope: Scope
        public let label: String
        public let statistics: MatchStatistics

        public init(scope: Scope, label: String, statistics: MatchStatistics) {
            self.scope = scope
            self.label = label
            self.statistics = statistics
        }
    }

    /// One labelled slice the caller wants exported, as typed data.
    public struct Slice: Sendable {
        public let scope: Scope
        public let label: String
        public let matches: [MatchRecord]

        public init(scope: Scope, label: String, matches: [MatchRecord]) {
            self.scope = scope
            self.label = label
            self.matches = matches
        }
    }

    public struct Input: Sendable {
        public let slices: [Slice]

        public init(slices: [Slice]) {
            self.slices = slices
        }
    }

    private let statisticsUseCase = ComputeMatchStatisticsUseCase()

    public init() {}

    public func rows(_ input: Input) -> [Row] {
        input.slices.map {
            Row(
                scope: $0.scope,
                label: $0.label,
                statistics: statisticsUseCase.overall(matches: $0.matches)
            )
        }
    }

    /// Machine-readable CSV: stable English headers, dot decimals, RFC 4180
    /// quoting. Empty Wilson bounds when a slice has no matches.
    public func csv(rows: [Row]) -> String {
        var lines = ["scope,label,wins,losses,ties,matches,win_rate,wilson_low,wilson_high"]
        for row in rows {
            let stats = row.statistics
            let interval = stats.winRateWilsonInterval
            lines.append([
                row.scope.rawValue,
                Self.escaped(row.label),
                String(stats.wins),
                String(stats.losses),
                String(stats.ties),
                String(stats.totalMatches),
                Self.decimal(stats.winRate),
                interval.map { Self.decimal($0.lowerBound) } ?? "",
                interval.map { Self.decimal($0.upperBound) } ?? ""
            ].joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func decimal(_ value: Double) -> String {
        String(format: "%.4f", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    private static func escaped(_ field: String) -> String {
        guard field.contains(",") || field.contains("\"") || field.contains("\n") else {
            return field
        }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
