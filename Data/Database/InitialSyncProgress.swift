import Foundation

struct InitialSyncProgress {
    let totalSets: Int
    let completedSets: Int
    let currentSetName: String
    let phase: Phase

    enum Phase {
        case loadingMetadata
        case downloadingCards
        case finalizing
    }

    var fraction: Double {
        guard totalSets > 0 else { return 0 }
        return Double(completedSets) / Double(totalSets)
    }
}
