import Foundation

/// Derived tags used by filters, statistics and rotation alerts. Computed by
/// `BuildCardSearchIndexUseCase` via `CardTagBuilder`.
public enum CompetitiveTag: String, Sendable, Hashable, Codable, CaseIterable {
    case pokemon
    case trainer
    case energy

    case hasAbility
    case hasAttack
    case highDamage
    case freeRetreat
    case lowRetreat
    case basicPokemon
    case evolutionPokemon

    case item
    case supporter
    case stadium
    case tool
    case technicalMachine
    case specialEnergy

    case pokemonEx
    case megaPokemonEx
    case aceSpec
    case radiant

    case searchCard
    case drawSupport
    case energyAcceleration
    case switching
    case healing
    case disruption
}
