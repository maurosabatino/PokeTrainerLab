import Foundation
@testable import PokeTrainerLabDomain

// Lightweight in-memory repositories used by use-case tests that exercise
// async APIs. No mocking framework needed — the domain owns its contracts.

actor InMemoryCardOwnershipRepository: CardOwnershipRepository {
    private var storage: [String: CardOwnership]

    init(initial: [CardOwnership] = []) {
        self.storage = Dictionary(uniqueKeysWithValues: initial.map { ($0.variantID, $0) })
    }

    func ownerships() async throws -> [CardOwnership] {
        Array(storage.values)
    }

    func ownership(for variantID: String) async throws -> CardOwnership? {
        storage[variantID]
    }

    func save(_ ownership: CardOwnership) async throws {
        storage[ownership.variantID] = ownership
    }

    func deleteOwnership(for variantID: String) async throws {
        storage[variantID] = nil
    }
}

actor InMemoryCardRepository: CardRepository {
    private var allCards: [PokemonCard]
    private var knownAbbreviations: Set<String>

    init(cards: [PokemonCard] = [], knownAbbreviations: Set<String>? = nil) {
        self.allCards = cards
        self.knownAbbreviations = knownAbbreviations ?? Set(cards.map(\.setAbbreviation))
    }

    func setKnownAbbreviations(_ abbreviations: Set<String>) {
        knownAbbreviations = abbreviations
    }

    func add(_ card: PokemonCard) {
        allCards.append(card)
        knownAbbreviations.insert(card.setAbbreviation)
    }

    func cards() async throws -> [PokemonCard] { allCards }

    func cards(set: CardSet) async throws -> [PokemonCard] {
        allCards.filter { $0.setCode == set.code && $0.language == set.language }
    }

    func card(id: PokemonCard.ID, language: CardLanguage) async throws -> PokemonCard {
        guard let match = allCards.first(where: { $0.id == id && $0.language == language }) else {
            throw CardRepositoryError.cardNotFound(id: id)
        }
        return match
    }

    func cards(matchingDeckLimitID deckLimitID: String, language: CardLanguage) async throws -> [PokemonCard] {
        allCards.filter { $0.identity.deckLimitID == deckLimitID && $0.language == language }
    }

    func cards(matchingName name: String, language: CardLanguage) async throws -> [PokemonCard] {
        let normalized = name.normalizedForSearch
        return allCards.filter { $0.name.normalizedForSearch.contains(normalized) && $0.language == language }
    }

    func cards(setAbbreviation: String, collectorNumber: String, language: CardLanguage) async throws -> [PokemonCard] {
        guard knownAbbreviations.contains(setAbbreviation) else {
            throw CardRepositoryError.setNotInCatalog(abbreviation: setAbbreviation)
        }
        return allCards.filter {
            $0.setAbbreviation == setAbbreviation
                && $0.collectorNumber.numerator == collectorNumber
                && $0.language == language
        }
    }
}

actor InMemoryMatchRecordRepository: MatchRecordRepository {
    private var storage: [MatchRecord.ID: MatchRecord]

    init(initial: [MatchRecord] = []) {
        self.storage = Dictionary(uniqueKeysWithValues: initial.map { ($0.id, $0) })
    }

    func matches() async throws -> [MatchRecord] { Array(storage.values) }
    func match(id: MatchRecord.ID) async throws -> MatchRecord? { storage[id] }
    func matches(deckID: Deck.ID) async throws -> [MatchRecord] {
        storage.values.filter { $0.deckID == deckID }
    }
    func matches(in dateRange: ClosedRange<Date>) async throws -> [MatchRecord] {
        storage.values.filter { dateRange.contains($0.playedAt) }
    }
    func save(_ match: MatchRecord) async throws { storage[match.id] = match }
    func delete(id: MatchRecord.ID) async throws { storage[id] = nil }
}

actor InMemoryMatchupMatrixRepository: MatchupMatrixRepository {
    private var storage: [MatchupEntry.ID: MatchupEntry]

    init(initial: [MatchupEntry] = []) {
        self.storage = Dictionary(uniqueKeysWithValues: initial.map { ($0.id, $0) })
    }

    func entries(deckID: Deck.ID) async throws -> [MatchupEntry] {
        storage.values.filter { $0.deckID == deckID }
    }
    func save(_ entry: MatchupEntry) async throws { storage[entry.id] = entry }
    func deleteEntry(id: MatchupEntry.ID) async throws { storage[id] = nil }
}

actor InMemoryDeckNoteRepository: DeckNoteRepository {
    private var storage: [Deck.ID: DeckNote]

    init(initial: [DeckNote] = []) {
        self.storage = Dictionary(uniqueKeysWithValues: initial.map { ($0.deckID, $0) })
    }

    func note(for deckID: Deck.ID) async throws -> DeckNote? { storage[deckID] }
    func save(_ note: DeckNote) async throws { storage[note.deckID] = note }
    func delete(for deckID: Deck.ID) async throws { storage[deckID] = nil }
}
