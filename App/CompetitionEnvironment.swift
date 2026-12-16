import PokeTrainerLabDomain
import SwiftUI

private struct CompetitionRepositoryKey: EnvironmentKey {
    static let defaultValue: (any MatchRecordRepository & MatchupMatrixRepository)? = nil
}

extension EnvironmentValues {
    var competitionRepository: (any MatchRecordRepository & MatchupMatrixRepository)? {
        get { self[CompetitionRepositoryKey.self] }
        set { self[CompetitionRepositoryKey.self] = newValue }
    }
}
