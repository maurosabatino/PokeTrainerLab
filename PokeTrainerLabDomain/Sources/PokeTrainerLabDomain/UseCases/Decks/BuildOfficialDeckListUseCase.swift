import Foundation

/// Builds the data printed on the official Play! Pokémon deck list form
/// from a deck, the local catalog and the player profile.
///
/// Names, set abbreviations, collector numbers and regulation marks come
/// from the catalog exactly as stored. Entries the catalog cannot
/// resolve (missing variant, unknown section, unresolved import lines)
/// are returned as declared unresolved rows instead of being dropped or
/// guessed, and empty profile fields are reported as missing so the UI
/// can offer to fill them in before exporting.
public struct BuildOfficialDeckListUseCase: Sendable {
    public struct Input: Sendable {
        public let deck: Deck
        public let cardsByVariantID: [String: PokemonCard]
        public let profile: UserProfile
        public let format: OfficialDeckListFormat
        /// "Today" for the age-division season calculation; injected so
        /// tests do not depend on the clock.
        public let referenceDate: Date
        public let calendar: Calendar

        public init(
            deck: Deck,
            cardsByVariantID: [String: PokemonCard],
            profile: UserProfile,
            format: OfficialDeckListFormat,
            referenceDate: Date = Date(),
            calendar: Calendar = .current
        ) {
            self.deck = deck
            self.cardsByVariantID = cardsByVariantID
            self.profile = profile
            self.format = format
            self.referenceDate = referenceDate
            self.calendar = calendar
        }
    }

    public init() {}

    public func execute(_ input: Input) -> OfficialDeckListDocument {
        var pokemonByVariantID: [String: OfficialDeckListPokemonRow] = [:]
        var trainerByName: [String: Int] = [:]
        var energyByName: [String: Int] = [:]
        var unresolved: [OfficialDeckListUnresolvedRow] = []

        for deckCard in input.deck.cards where deckCard.quantity > 0 {
            guard let card = input.cardsByVariantID[deckCard.variantID],
                  let section = resolvedSection(deckCard: deckCard, card: card)
            else {
                unresolved.append(OfficialDeckListUnresolvedRow(
                    quantity: deckCard.quantity, label: deckCard.variantID
                ))
                continue
            }
            switch section {
            case .pokemon:
                let existing = pokemonByVariantID[deckCard.variantID]
                pokemonByVariantID[deckCard.variantID] = OfficialDeckListPokemonRow(
                    quantity: (existing?.quantity ?? 0).saturatedAdding(deckCard.quantity),
                    name: card.name,
                    setAbbreviation: setAbbreviation(card),
                    collectorNumber: card.collectorNumber.numerator,
                    regulationMark: regulationMark(card)
                )
            case .trainer:
                trainerByName[card.name] =
                    (trainerByName[card.name] ?? 0).saturatedAdding(deckCard.quantity)
            case .energy:
                energyByName[card.name] =
                    (energyByName[card.name] ?? 0).saturatedAdding(deckCard.quantity)
            case .unknown:
                unresolved.append(OfficialDeckListUnresolvedRow(
                    quantity: deckCard.quantity, label: deckCard.variantID
                ))
            }
        }

        for line in input.deck.unresolvedImportLines where line.quantity > 0 {
            unresolved.append(OfficialDeckListUnresolvedRow(
                quantity: line.quantity,
                label: "\(line.name) \(line.setCode) \(line.collectorNumber)"
            ))
        }

        let pokemonRows = pokemonByVariantID.values.sorted { nameOrder($0.name, $1.name) }
        let profile = input.profile
        let birthDate = profile.dateOfBirth.flatMap { $0.isValid ? $0 : nil }
        let division = profile.effectiveAgeDivision(
            on: input.referenceDate, calendar: input.calendar
        )

        var missing: [OfficialDeckListMissingField] = []
        if profile.playerName.isEmpty { missing.append(.playerName) }
        if profile.playerID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            missing.append(.playerID)
        }
        if birthDate == nil { missing.append(.dateOfBirth) }
        if division == nil { missing.append(.ageDivision) }

        return OfficialDeckListDocument(
            deckName: input.deck.name,
            format: input.format,
            playerName: profile.playerName,
            playerID: profile.playerID.trimmingCharacters(in: .whitespacesAndNewlines),
            dateOfBirthText: birthDate?.formattedForOfficialForm ?? "",
            ageDivision: division,
            pokemonRows: pokemonRows,
            trainerRows: nameRows(trainerByName),
            energyRows: nameRows(energyByName),
            unresolvedRows: unresolved.sorted { nameOrder($0.label, $1.label) },
            missingFields: missing,
            missingRegulationMarkCount: pokemonRows.filter { $0.regulationMark == nil }.count
        )
    }

    /// The deck's stored section wins; an `.unknown` section falls back
    /// to the catalog card type, and only a still-unknown card is
    /// declared unresolved.
    private func resolvedSection(deckCard: DeckCard, card: PokemonCard) -> DeckSection? {
        if deckCard.section != .unknown { return deckCard.section }
        switch card.cardType {
        case .pokemon: return .pokemon
        case .trainer: return .trainer
        case .energy: return .energy
        case .unknown: return nil
        }
    }

    private func setAbbreviation(_ card: PokemonCard) -> String {
        card.setAbbreviation.isEmpty
            ? card.setCode.uppercased()
            : card.setAbbreviation.uppercased()
    }

    private func regulationMark(_ card: PokemonCard) -> String? {
        let mark = card.regulationMark?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return mark.isEmpty ? nil : mark
    }

    private func nameRows(_ quantitiesByName: [String: Int]) -> [OfficialDeckListNameRow] {
        quantitiesByName
            .map { OfficialDeckListNameRow(quantity: $0.value, name: $0.key) }
            .sorted { nameOrder($0.name, $1.name) }
    }

    private func nameOrder(_ lhs: String, _ rhs: String) -> Bool {
        lhs.localizedStandardCompare(rhs) == .orderedAscending
    }
}
