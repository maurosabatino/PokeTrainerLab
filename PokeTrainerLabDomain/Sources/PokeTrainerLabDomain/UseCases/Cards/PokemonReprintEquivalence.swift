import Foundation

/// Deck-limit identity limits candidate lookup, but is deliberately not gameplay identity:
/// it groups Pokémon that share a name even if they have unrelated effects.
enum PokemonReprintEquivalence {
    static func matches(_ lhs: PokemonCard, _ rhs: PokemonCard) -> Bool {
        guard lhs.language == rhs.language, lhs.identity.deckLimitID == rhs.identity.deckLimitID,
              lhs.ruleIdentity == rhs.ruleIdentity,
              let left = BattleProfile(card: lhs), let right = BattleProfile(card: rhs) else { return false }
        let dexIDsAgree = left.dexIDs.isEmpty || right.dexIDs.isEmpty || left.dexIDs == right.dexIDs
        return dexIDsAgree && left.stats == right.stats && left.rules == right.rules
    }

    private struct BattleProfile {
        let dexIDs: [Int]
        let stats: Stats
        let rules: [Rule: Int]

        init?(card: PokemonCard) {
            guard card.cardType == .pokemon, let details = card.pokemonDetails,
                  let hp = details.hp, let retreat = details.retreatCost,
                  !details.types.isEmpty, !details.types.contains(.unknown),
                  let stage = normalizedStage(details.stage),
                  let resistances = details.resistances ?? verifiedLegacyResistances(card) else { return nil }

            let evolution = normalizedText(details.evolvesFrom)
            guard stage == "basic" || evolution != nil else { return nil }
            let weakness = details.weakness.map(Modifier.init)
            let resistanceKeys = resistances.map(Modifier.init)
            guard weakness?.isKnown ?? true, resistanceKeys.allSatisfy(\.isKnown) else { return nil }

            var ruleCounts: [Rule: Int] = [:]
            var hasAttackOrAbility = false
            for block in card.rules {
                if isFlavor(block, card: card) { continue }
                guard let rule = Rule(block) else { return nil }
                switch rule {
                case .attack, .ability: hasAttackOrAbility = true
                case .box: break
                }
                ruleCounts[rule, default: 0] += 1
            }
            guard hasAttackOrAbility else { return nil }

            dexIDs = details.dexIDs
            stats = Stats(
                stage: stage, evolution: evolution, hp: hp, types: Set(details.types),
                weakness: weakness, resistances: Set(resistanceKeys), retreat: retreat
            )
            rules = ruleCounts
        }
    }

    private struct Stats: Equatable {
        let stage: String
        let evolution: String?
        let hp: Int
        let types: Set<EnergyType>
        let weakness: Modifier?
        let resistances: Set<Modifier>
        let retreat: Int
    }

    private struct Modifier: Hashable {
        let types: Set<EnergyType>
        let operation: String?
        let amount: Int?

        init(_ value: CardWeakness) {
            types = Set(value.types)
            operation = normalizedModifier(value.operatorSymbol)
            amount = value.amount
        }

        var isKnown: Bool { !types.isEmpty && !types.contains(.unknown) && amount != nil }
    }

    private enum Rule: Hashable {
        case attack(name: String, effect: String?, cost: [EnergyType], damage: String?)
        case ability(name: String, effect: String)
        case box(type: String, kind: String?, name: String?, effect: String?)

        init?(_ block: CardRuleBlock) {
            switch block {
            case let .attack(attack):
                guard let name = normalizedText(attack.name), !attack.cost.contains(.unknown) else { return nil }
                let parsedDamage = normalizedModifier(attack.damage?.rawValue)
                let damage = parsedDamage.map { Int($0).map(String.init) ?? $0 }
                    ?? attack.damage?.amount.map(String.init)
                let effect = normalizedText(attack.text)
                guard damage != nil || effect != nil else { return nil }
                self = .attack(
                    name: name, effect: effect, cost: attack.cost.sorted { $0.rawValue < $1.rawValue }, damage: damage
                )
            case let .ability(ability):
                guard let name = normalizedText(ability.name), let effect = normalizedText(ability.text) else { return nil }
                self = .ability(name: name, effect: effect)
            case let .textBox(box):
                self = Self.box("text", box)
            case let .reminder(box):
                self = Self.box("reminder", box)
            case let .unknown(box):
                self = Self.box("unknown", box)
            }
        }

        private static func box(_ type: String, _ box: CardTextBox) -> Self {
            .box(type: type, kind: normalizedText(box.kind), name: normalizedText(box.name), effect: normalizedText(box.text))
        }
    }

    private static func normalizedStage(_ raw: String?) -> String? {
        switch normalizedText(raw)?.filter({ $0.isLetter || $0.isNumber }) {
        case "basic", "base": "basic"
        case "stage1", "fase1": "stage1"
        case "stage2", "fase2": "stage2"
        default: nil
        }
    }

    private static func normalizedText(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let normalized = raw.precomposedStringWithCanonicalMapping
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "‘", with: "'")
            .replacingOccurrences(of: "“", with: "\"")
            .replacingOccurrences(of: "”", with: "\"")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .lowercased()
        return normalized.isEmpty ? nil : normalized
    }

    private static func normalizedModifier(_ raw: String?) -> String? {
        normalizedText(raw)?
            .replacingOccurrences(of: "x", with: "×")
            .replacingOccurrences(of: "−", with: "-")
            .filter { !$0.isWhitespace }
    }

    private static func isFlavor(_ block: CardRuleBlock, card: PokemonCard) -> Bool {
        guard case let .textBox(box) = block, card.sourceMetadata.provider == .tcgDex else { return false }
        if box.kind == "flavor" { return true }
        // Older TCGdex mapping conflated description and effect. Ignore only
        // verified Pokédex text for these exact English printings.
        guard box.kind == "effect", card.language == .english,
              let number = Int(card.collectorNumber.numerator) else { return false }
        let text = normalizedText(box.text)
        switch (card.identity.deckLimitID, card.setCode, number) {
        case ("decklimit_pokemon_munkidori", "sv06", 95), ("decklimit_pokemon_munkidori", "me02.5", 99):
            return text == "munkidori keeps itself somewhere safe while it toys with its foes, using psychokinesis to induce intense dizziness."
        case ("decklimit_pokemon_budew", "me02.5", 16), ("decklimit_pokemon_budew", "me02.5", 221):
            return text == "the pollen it releases contains poison. if this pokémon is raised on clean water, the poison's toxicity is increased."
        default:
            return false
        }
    }

    private static func verifiedLegacyResistances(_ card: PokemonCard) -> [CardWeakness]? {
        // These exact records were checked against both Italian and English
        // TCGdex /v2/{lang}/cards. Legacy rows did not persist resistances.
        // Leave all other unknowns unverified until their normal refresh.
        guard card.sourceMetadata.provider == .tcgDex, let number = Int(card.collectorNumber.numerator) else { return nil }
        switch (card.identity.deckLimitID, card.setCode, number) {
        case ("decklimit_pokemon_munkidori", "sv06", 95),
             ("decklimit_pokemon_munkidori", "sv06.5", 72),
             ("decklimit_pokemon_munkidori", "sv08.5", 44),
             ("decklimit_pokemon_munkidori", "me02.5", 99):
            return [CardWeakness(types: [.fighting], operatorSymbol: "-", amount: 30)]
        case ("decklimit_pokemon_budew", "sv08.5", 4),
             ("decklimit_pokemon_budew", "me02.5", 16),
             ("decklimit_pokemon_budew", "me02.5", 221),
             ("decklimit_pokemon_charmander", "sv03.5", 4),
             ("decklimit_pokemon_charmander", "sv03.5", 168),
             ("decklimit_pokemon_charmander", "sv04.5", 109),
             ("decklimit_pokemon_charmander", "svp", 44),
             ("decklimit_pokemon_charmander", "svp", 47),
             ("decklimit_pokemon_fezandipiti-ex", "sv06.5", 38),
             ("decklimit_pokemon_fezandipiti-ex", "sv06.5", 84),
             ("decklimit_pokemon_fezandipiti-ex", "me02.5", 142),
             ("decklimit_pokemon_fezandipiti-ex", "me02.5", 288):
            return []
        default:
            return nil
        }
    }
}
