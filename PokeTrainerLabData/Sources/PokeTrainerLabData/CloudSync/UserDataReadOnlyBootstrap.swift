import Foundation
import GRDB
import PokeTrainerLabDomain

/// Aggregate-only evidence, safe to display or export. No card identity,
/// payload, user account, deck name or record id is included.
public struct UserDataBootstrapReport: Codable, Equatable, Sendable {
    public let checkedAt: Date
    public let remoteDecks: Int
    public let remoteOwnershipVariants: Int
    public let remoteCopies: Int
    public let localDecks: Int
    public let localOwnershipVariants: Int
    public let localCopies: Int
    public let matchingDecks: Int
    public let matchingOwnership: Int
    public let mismatchedDecks: Int
    public let mismatchedOwnership: Int
    public let localOnlyDecks: Int
    public let localOnlyOwnership: Int
    public let importableDecks: Int
    public let importableOwnership: Int
    public let importableCopies: Int
    public let unknownCatalogVariants: Int
    public let reconstructedVariants: Int
    public let invalidRecords: Int
    public let tombstones: Int
    public let otherLiveRecords: [String: Int]
}

public struct UserDataBootstrapPlan: Sendable {
    public let report: UserDataBootstrapReport
    let missingDecks: [Deck]
    let missingOwnership: [CardOwnership]
    let derivedPrintings: [PokemonCard]
}

public struct UserDataBootstrapResult: Sendable, Equatable {
    public let insertedDecks: Int
    public let insertedOwnership: Int
    public let insertedDerivedPrintings: Int
    public init(insertedDecks: Int, insertedOwnership: Int, insertedDerivedPrintings: Int = 0) {
        self.insertedDecks = insertedDecks
        self.insertedOwnership = insertedOwnership
        self.insertedDerivedPrintings = insertedDerivedPrintings
    }
}

public enum UserDataBootstrapError: Error, LocalizedError {
    case unavailable(UserDataSyncUnavailableReason)
    public var errorDescription: String? {
        switch self {
        case let .unavailable(reason): return "iCloud non disponibile: \(reason.rawValue)"
        }
    }
}

/// A pull-only capability with no sync engine, upload operation, state
/// store or tombstone application. Preview validates the same envelopes as
/// the iOS sync engine. Local import is separate and explicitly additive.
public struct UserDataReadOnlyBootstrap: Sendable {
    private let provider: any UserDataSyncReadProvider
    private let clock: any UserDataSyncClock
    public init(provider: any UserDataSyncReadProvider, clock: any UserDataSyncClock = SystemUserDataSyncClock()) {
        self.provider = provider
        self.clock = clock
    }

    public func preview(localDecks: [Deck], localOwnership: [CardOwnership], catalogVariantIDs: Set<String>,
                        catalogRepository: (any CardRepository)? = nil) async throws -> UserDataBootstrapPlan {
        switch await provider.availability() {
        case .available: break
        case let .unavailable(reason): throw UserDataBootstrapError.unavailable(reason)
        }
        let remote = try await provider.pull(since: nil)
        try Task.checkCancellation()
        let derived: [PokemonCard]
        if let catalogRepository {
            let references = remote.filter { $0.kind == .ownership && !$0.isTombstone && !catalogVariantIDs.contains($0.recordID) }
                .compactMap { DexDerivedPrinting(variantID: $0.recordID) }
            let baseIDs = Set(references.map(\.baseID))
            let baseCards = try await catalogRepository.cards(variantIDs: baseIDs, deckLimitIDs: [], functionalCardIDs: [])
            let byID = Dictionary(grouping: baseCards.filter { $0.id == $0.identity.variantID }, by: \.id)
            derived = references.compactMap { ref in
                guard let matches = byID[ref.baseID], matches.count == 1, let base = matches.first else { return nil }
                return ref.materialize(from: base)
            }
        } else { derived = [] }
        try Task.checkCancellation()
        return Self.plan(remote: remote, localDecks: localDecks, localOwnership: localOwnership,
                         catalogVariantIDs: catalogVariantIDs, now: clock.now(), derivedPrintings: derived)
    }

    static func plan(remote: [SyncRecordEnvelope], localDecks: [Deck], localOwnership: [CardOwnership],
                     catalogVariantIDs: Set<String>, now: Date, derivedPrintings: [PokemonCard] = []) -> UserDataBootstrapPlan {
        var valid: [SyncRecordEnvelope] = []
        var invalidIDs = Set<String>()
        for envelope in remote {
            switch SyncEnvelopeMapper.validated(envelope, now: now) {
            case let .valid(record): valid.append(record)
            case .invalid: invalidIDs.insert(SyncEnvelopeMapper.canonicalID(kind: envelope.kind, recordID: envelope.recordID))
            }
        }
        // Never import a conflicting duplicate or malformed identity.
        let grouped = Dictionary(grouping: valid, by: \.id)
        for (id, items) in grouped where Set(items).count > 1 { invalidIDs.insert(id) }
        let unique = grouped.compactMap { id, items in invalidIDs.contains(id) ? nil : items.first }
        let live = unique.filter { !$0.isTombstone }
        let remoteDecks = live.filter { $0.kind == .deck }.compactMap { try? SyncEnvelopeMapper.deck(from: $0) }
        let remoteOwnership = live.filter { $0.kind == .ownership }.compactMap { try? SyncEnvelopeMapper.ownership(from: $0) }.filter(\.isOwned)
        let localDeckMap = Dictionary(localDecks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let localOwnershipMap = localOwnership.dictionaryByVariantID()

        let remoteOwnershipIDs = Set(remoteOwnership.map(\.id))
        let derived = Dictionary(derivedPrintings.filter {
            remoteOwnershipIDs.contains($0.id) && !catalogVariantIDs.contains($0.id)
        }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }).values.sorted { $0.id < $1.id }
        let effectiveIDs = catalogVariantIDs.union(derived.map(\.id))
        let missingDecks = remoteDecks.filter { localDeckMap[$0.id] == nil }
        let missingOwnership = remoteOwnership.filter { localOwnershipMap[$0.id] == nil && effectiveIDs.contains($0.id) }
        let equalDecks = remoteDecks.filter { localDeckMap[$0.id] == $0 }.count
        let equalOwnership = remoteOwnership.filter {
            guard let own = localOwnershipMap[$0.id] else { return false }
            return own.copiesCount == $0.copiesCount && own.copiesByLanguage == $0.copiesByLanguage
        }.count
        let remoteDeckIDs = Set(remoteDecks.map(\.id))
        let report = UserDataBootstrapReport(
            checkedAt: now, remoteDecks: remoteDecks.count,
            remoteOwnershipVariants: remoteOwnership.count, remoteCopies: Int.saturatedSum(remoteOwnership.map(\.copiesCount)),
            localDecks: localDecks.count, localOwnershipVariants: localOwnership.filter(\.isOwned).count,
            localCopies: Int.saturatedSum(localOwnership.map(\.copiesCount)), matchingDecks: equalDecks, matchingOwnership: equalOwnership,
            mismatchedDecks: remoteDecks.filter { localDeckMap[$0.id] != nil }.count - equalDecks,
            mismatchedOwnership: remoteOwnership.filter { localOwnershipMap[$0.id] != nil }.count - equalOwnership,
            localOnlyDecks: localDecks.filter { !remoteDeckIDs.contains($0.id) }.count,
            localOnlyOwnership: localOwnership.filter { $0.isOwned && !remoteOwnershipIDs.contains($0.id) }.count,
            importableDecks: missingDecks.count, importableOwnership: missingOwnership.count,
            importableCopies: Int.saturatedSum(missingOwnership.map(\.copiesCount)),
            unknownCatalogVariants: remoteOwnership.filter { !effectiveIDs.contains($0.id) }.count,
            reconstructedVariants: derived.count,
            invalidRecords: invalidIDs.count, tombstones: unique.filter(\.isTombstone).count,
            otherLiveRecords: Dictionary(grouping: live.filter { $0.kind != .deck && $0.kind != .ownership }, by: { $0.kind.rawValue }).mapValues(\.count)
        )
        return UserDataBootstrapPlan(report: report, missingDecks: missingDecks, missingOwnership: missingOwnership, derivedPrintings: derived)
    }

    /// The report is a snapshot, not an instruction to merge. Each insert
    /// rechecks current local state inside the repository write, so edits
    /// made after preview always survive. No delete, overwrite or push.
    public static func importMissing(_ plan: UserDataBootstrapPlan, deckRepository: FileDeckRepository,
                                     database: AppDatabase) async throws -> UserDataBootstrapResult {
        try Task.checkCancellation()
        let insertedDecks = try await deckRepository.insertMissingCloudDecks(plan.missingDecks)
        try Task.checkCancellation()
        let result = try await database.dbWriter.write { db in
            var inserted = 0, printings = 0
            for card in plan.derivedPrintings {
                guard let derived = DexDerivedPrinting(variantID: card.id),
                      try Bool.fetchOne(db, sql: "SELECT EXISTS(SELECT 1 FROM pokemon_card WHERE variant_id = ?)", arguments: [derived.baseID]) == true,
                      try Bool.fetchOne(db, sql: "SELECT EXISTS(SELECT 1 FROM pokemon_card WHERE variant_id = ?)", arguments: [card.id]) == false else { continue }
                try RecordMappers.record(from: card).insert(db, onConflict: .ignore)
                printings += db.changesCount
            }
            for ownership in plan.missingOwnership {
                guard try CardOwnershipRecord.fetchOne(db, key: ownership.id) == nil,
                      try Bool.fetchOne(db, sql: "SELECT EXISTS(SELECT 1 FROM pokemon_card WHERE variant_id = ?)", arguments: [ownership.id]) == true else { continue }
                try RecordMappers.record(from: ownership).upsert(db)
                inserted += 1
            }
            return (inserted, printings)
        }
        return .init(insertedDecks: insertedDecks, insertedOwnership: result.0, insertedDerivedPrintings: result.1)
    }
}
