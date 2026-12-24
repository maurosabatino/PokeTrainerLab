import Foundation

/// AI coaching (v0.6) is bring-your-own-key: the user adds a free-tier key
/// from a provider they chose, in Settings, and pays nothing through the
/// app. The app ships no key and no provider account, so there is no cost
/// to the developer and nothing runs until the user opts in.
///
/// The provider boundary is a typed protocol (no closure-parameterized
/// logic): a future free provider is a new conformance, not a refactor.
public enum AICoachingProviderKind: String, Sendable, Hashable, Codable, CaseIterable {
    case gemini

    /// Model used until the user types another one. Verified 2026-12-17
    /// against Google's Gemini API pricing/rate-limit docs (via the
    /// December 2026 readings of that page): `gemini-3.5-flash-lite` is on
    /// the free tier, is where deprecated `gemini-2.5-flash` requests now
    /// auto-route, and has a far larger daily free quota than the Flash
    /// models. Free-tier availability and limits are Google's to change,
    /// which is why the model ID stays user-editable in Settings.
    public var defaultModelID: String {
        switch self {
        case .gemini:
            return "gemini-3.5-flash-lite"
        }
    }

    /// Other model IDs shown as suggestions in Settings. All were listed
    /// as free-tier on the same pricing page; none is guaranteed to stay
    /// free, and the field accepts any ID the user's key can call.
    public var suggestedModelIDs: [String] {
        switch self {
        case .gemini:
            return ["gemini-3.5-flash-lite", "gemini-3.6-flash", "gemini-3.8-flash"]
        }
    }
}

/// One coaching generation request. `systemPrompt` and `userPrompt` are
/// exactly what the payload preview shows the user before consent; the
/// provider must send them verbatim and add nothing else about the user.
public struct AICoachingRequest: Sendable, Hashable {
    public let modelID: String
    public let systemPrompt: String
    public let userPrompt: String
    public let maxOutputTokens: Int

    public init(
        modelID: String, systemPrompt: String, userPrompt: String,
        maxOutputTokens: Int = 2_048
    ) {
        self.modelID = modelID
        self.systemPrompt = systemPrompt
        self.userPrompt = userPrompt
        self.maxOutputTokens = maxOutputTokens
    }
}

public struct AICoachingResponse: Sendable, Hashable {
    public let text: String
    public let modelID: String

    public init(text: String, modelID: String) {
        self.text = text
        self.modelID = modelID
    }
}

/// Typed coaching failures. The UI maps each case to an honest localized
/// message; raw provider payloads (which can echo request details) are
/// never surfaced or logged.
public enum AICoachingError: Error, Sendable, Equatable {
    /// Opt-in is off or no key is stored: nothing was sent.
    case notConfigured
    /// The provider rejected the key (HTTP 400/401/403 key errors).
    case invalidAPIKey
    /// HTTP 429: free-tier quota or rate limit. `retryAfterSeconds` comes
    /// from the provider's Retry-After / retryDelay when it sends one.
    case quotaExceeded(retryAfterSeconds: Int?)
    /// The configured model ID is unknown or not available to this key.
    case modelUnavailable(modelID: String)
    /// The provider refused the prompt (safety/blocked) with no text.
    case blocked
    case emptyResponse
    case invalidResponse
    case network
    case server(statusCode: Int)
    case cancelled
}

/// A text-generation provider the user can bring a free key for.
///
/// `apiKey` is passed per call from the Keychain store and must travel
/// only in an authorization header: never in a URL, a log line, an error
/// message, or persisted state.
public protocol AICoachingProvider: Sendable {
    var kind: AICoachingProviderKind { get }
    func generate(_ request: AICoachingRequest, apiKey: String) async throws -> AICoachingResponse
    /// Checks key + model without generating text, so testing the
    /// connection does not consume generation quota.
    func validateConnection(modelID: String, apiKey: String) async throws
}

/// User choices for coaching. Deliberately contains no API key: the key
/// lives only in the Keychain (see `APIKeyStoring`), never in
/// UserDefaults, backups, or sync payloads.
public struct AICoachingPreferences: Sendable, Hashable, Codable {
    public var isEnabled: Bool
    public var providerKind: AICoachingProviderKind
    public var modelID: String

    public init(
        isEnabled: Bool = false,
        providerKind: AICoachingProviderKind = .gemini,
        modelID: String = AICoachingProviderKind.gemini.defaultModelID
    ) {
        self.isEnabled = isEnabled
        self.providerKind = providerKind
        self.modelID = modelID
    }

    public static let disabled = AICoachingPreferences()
}

public protocol AICoachingPreferencesRepository: Sendable {
    func load() -> AICoachingPreferences
    func save(_ preferences: AICoachingPreferences)
}

/// Secure storage for the user's provider key. The production
/// implementation is the iOS Keychain; tests use an in-memory fake.
/// Implementations must not log the key or copy it anywhere else.
public protocol APIKeyStoring: Sendable {
    func loadAPIKey(for kind: AICoachingProviderKind) throws -> String?
    func saveAPIKey(_ apiKey: String, for kind: AICoachingProviderKind) throws
    func removeAPIKey(for kind: AICoachingProviderKind) throws
}
