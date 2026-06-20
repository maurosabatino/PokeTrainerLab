import Foundation
import PokeTrainerLabDomain

public struct SyncResult: Sendable, Hashable {
    public let provider: CardSourceProvider
    public let languages: [CardLanguage]
    public let seriesUpserted: Int
    public let seriesSkipped: Int
    public let setsUpserted: Int
    public let setsSkipped: Int
    public let cardsUpserted: Int
    public let cardsSkipped: Int
    public let failures: [SyncFailure]

    public init(
        provider: CardSourceProvider,
        languages: [CardLanguage] = [],
        seriesUpserted: Int = 0,
        seriesSkipped: Int = 0,
        setsUpserted: Int = 0,
        setsSkipped: Int = 0,
        cardsUpserted: Int = 0,
        cardsSkipped: Int = 0,
        failures: [SyncFailure] = []
    ) {
        self.provider = provider
        self.languages = languages
        self.seriesUpserted = seriesUpserted
        self.seriesSkipped = seriesSkipped
        self.setsUpserted = setsUpserted
        self.setsSkipped = setsSkipped
        self.cardsUpserted = cardsUpserted
        self.cardsSkipped = cardsSkipped
        self.failures = failures
    }

    public var hasFailures: Bool { !failures.isEmpty }
}

public struct SyncFailure: Sendable, Hashable {
    public enum Stage: String, Sendable {
        case series
        case sets
        case cards
    }
    public let stage: Stage
    public let language: CardLanguage
    public let setCode: String?
    public let message: String

    public init(stage: Stage, language: CardLanguage, setCode: String?, message: String) {
        self.stage = stage
        self.language = language
        self.setCode = setCode
        self.message = message
    }
}
