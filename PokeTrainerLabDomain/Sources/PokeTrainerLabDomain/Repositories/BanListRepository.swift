import Foundation

/// Persistence for the user-imported ban list. Synchronous and small (one
/// validated document), so legality checks can load the current list at
/// validation time and an import takes effect without an app restart.
public protocol BanListRepository: Sendable {
    func load() -> StoredBanList?
    func save(_ document: BanListDocument, importedAt: Date) throws
    func remove()
}

public extension BanListRepository {
    /// Current per-format ban lists; `.empty` when nothing is imported.
    var banLists: FormatBanLists {
        load()?.document.banLists ?? .empty
    }
}
