import Foundation

/// Everything the league-day feature persists, in one local store:
/// tournament-mode sessions, the manual Championship Points register
/// and lent/borrowed cards. Local to the device and fully offline;
/// not part of backup or iCloud sync (declared in the UI footer).
public struct LeagueDayStore: Sendable, Hashable, Codable {
    public var sessions: [LeagueDaySession]
    public var championshipPoints: [ChampionshipPointsEntry]
    public var loans: [CardLoan]

    public init(
        sessions: [LeagueDaySession] = [],
        championshipPoints: [ChampionshipPointsEntry] = [],
        loans: [CardLoan] = []
    ) {
        self.sessions = sessions
        self.championshipPoints = championshipPoints
        self.loans = loans
    }

    private enum CodingKeys: String, CodingKey {
        case sessions, championshipPoints, loans
    }

    /// Every collection is optional on decode: payloads written before a
    /// collection existed (or by a build that only knew some of them)
    /// still load, with the missing part reading as empty.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sessions = try container.decodeIfPresent([LeagueDaySession].self, forKey: .sessions) ?? []
        championshipPoints = try container.decodeIfPresent(
            [ChampionshipPointsEntry].self, forKey: .championshipPoints
        ) ?? []
        loans = try container.decodeIfPresent([CardLoan].self, forKey: .loans) ?? []
    }
}

public protocol LeagueDayRepository: Sendable {
    func store() async throws -> LeagueDayStore
    func saveSession(_ session: LeagueDaySession) async throws
    func deleteSession(id: LeagueDaySession.ID) async throws
    func saveChampionshipPoints(_ entry: ChampionshipPointsEntry) async throws
    func deleteChampionshipPoints(id: ChampionshipPointsEntry.ID) async throws
    func saveLoan(_ loan: CardLoan) async throws
    func deleteLoan(id: CardLoan.ID) async throws
}

public extension LeagueDayRepository {
    /// Outstanding loans only — what gap analysis needs.
    func outstandingLoans() async throws -> [CardLoan] {
        try await store().loans.filter { $0.outstandingQuantity > 0 }
    }
}
