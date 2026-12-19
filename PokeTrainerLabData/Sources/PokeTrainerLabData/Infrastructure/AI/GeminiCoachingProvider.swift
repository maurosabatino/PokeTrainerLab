import Foundation
import PokeTrainerLabDomain

/// HTTP boundary for the Gemini provider, as a typed protocol so tests
/// inject a fake transport (no closure-parameterized logic, no live
/// network in tests).
public protocol CoachingHTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

public struct URLSessionCoachingTransport: CoachingHTTPTransport {
    private let session: URLSession

    public init(session: URLSession? = nil) {
        self.session = session ?? BoundedHTTPDownload.ephemeralSession(
            timeoutForRequest: 60,
            timeoutForResource: 120
        )
    }

    /// Coaching answers are a few KB; 2 MB is generous and stops a
    /// hostile/broken endpoint from exhausting memory. Streamed, so the
    /// cap aborts the download instead of checking after the fact.
    /// Redirects stay on the same HTTPS host: the `x-goog-api-key`
    /// header must never be replayed to another host via a 3xx.
    public static let maximumResponseBytes = 2 * 1024 * 1024

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            return try await BoundedHTTPDownload.data(
                session: session,
                request: request,
                maximumBytes: Self.maximumResponseBytes,
                redirectPolicy: .sameHostHTTPS
            )
        } catch is BoundedHTTPDownloadError {
            throw AICoachingError.invalidResponse
        }
    }
}

/// Google Gemini (AI Studio) provider for AI coaching, using the user's
/// own free-tier key.
///
/// - Endpoint: `POST /v1beta/models/{model}:generateContent` on
///   generativelanguage.googleapis.com (official Gemini API reference,
///   checked 2026-12-17).
/// - The key travels only in the `x-goog-api-key` header: never in the
///   URL (URLs end up in logs/proxies), never logged, never persisted.
/// - No sampling parameters: newer Gemini models ignore/deprecate
///   temperature/topP/topK, so the request omits them entirely.
/// - `validateConnection` reads the model resource instead of generating,
///   so testing a key does not consume free-tier generation quota.
public struct GeminiCoachingProvider: AICoachingProvider {
    public let kind: AICoachingProviderKind = .gemini

    private let transport: any CoachingHTTPTransport
    private let logger: AppLogger?

    public init(
        transport: any CoachingHTTPTransport = URLSessionCoachingTransport(),
        logger: AppLogger? = nil
    ) {
        self.transport = transport
        self.logger = logger
    }

    public func generate(
        _ request: AICoachingRequest, apiKey: String
    ) async throws -> AICoachingResponse {
        let urlRequest = try Self.makeGenerateRequest(request, apiKey: apiKey)
        let (data, response) = try await send(urlRequest)
        try Self.throwIfError(data: data, response: response, modelID: request.modelID)
        return AICoachingResponse(
            text: try Self.parseGeneratedText(data),
            modelID: request.modelID
        )
    }

    public func validateConnection(modelID: String, apiKey: String) async throws {
        let urlRequest = try Self.makeModelRequest(modelID: modelID, apiKey: apiKey)
        let (data, response) = try await send(urlRequest)
        try Self.throwIfError(data: data, response: response, modelID: modelID)
    }

    private func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            return try await transport.send(request)
        } catch let error as AICoachingError {
            throw error
        } catch is CancellationError {
            throw AICoachingError.cancelled
        } catch let error as URLError where error.code == .cancelled {
            throw AICoachingError.cancelled
        } catch {
            // The underlying error can embed the request; log only its type.
            logger?.error("GeminiCoachingProvider transport failed: \(type(of: error))")
            throw AICoachingError.network
        }
    }

    // MARK: - Request building (internal for tests)

    static func makeGenerateRequest(
        _ request: AICoachingRequest, apiKey: String
    ) throws -> URLRequest {
        var urlRequest = try makeRequest(
            modelID: request.modelID, suffix: ":generateContent", apiKey: apiKey
        )
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body = GenerateContentBody(
            systemInstruction: .init(parts: [.init(text: request.systemPrompt)]),
            contents: [.init(role: "user", parts: [.init(text: request.userPrompt)])],
            generationConfig: .init(maxOutputTokens: request.maxOutputTokens)
        )
        urlRequest.httpBody = try JSONEncoder().encode(body)
        return urlRequest
    }

    static func makeModelRequest(modelID: String, apiKey: String) throws -> URLRequest {
        var urlRequest = try makeRequest(modelID: modelID, suffix: "", apiKey: apiKey)
        urlRequest.httpMethod = "GET"
        return urlRequest
    }

    private static func makeRequest(
        modelID: String, suffix: String, apiKey: String
    ) throws -> URLRequest {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty, trimmedKey.count <= 512 else {
            throw AICoachingError.notConfigured
        }
        // Model IDs come from a user-editable field: percent-encode the
        // model segment (slashes included) so it cannot rewrite the path.
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/:")
        let trimmedModel = modelID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedModel.isEmpty,
              let encodedModel = trimmedModel.addingPercentEncoding(
                  withAllowedCharacters: allowed
              ),
              let url = URL(
                  string: "https://generativelanguage.googleapis.com"
                      + "/v1beta/models/\(encodedModel)\(suffix)"
              )
        else {
            throw AICoachingError.modelUnavailable(modelID: modelID)
        }
        var urlRequest = URLRequest(url: url)
        urlRequest.setValue(trimmedKey, forHTTPHeaderField: "x-goog-api-key")
        urlRequest.timeoutInterval = 60
        return urlRequest
    }

    // MARK: - Response parsing (internal for tests)

    /// Joins the text parts of the first candidate, skipping thought
    /// parts. A blocked prompt or a candidate without text is a typed
    /// error, never an empty "success".
    static func parseGeneratedText(_ data: Data) throws -> String {
        let decoded: GenerateContentResponse
        do {
            decoded = try JSONDecoder().decode(GenerateContentResponse.self, from: data)
        } catch {
            throw AICoachingError.invalidResponse
        }
        if let blockReason = decoded.promptFeedback?.blockReason, !blockReason.isEmpty {
            throw AICoachingError.blocked
        }
        let parts = decoded.candidates?.first?.content?.parts ?? []
        let text = parts
            .filter { $0.thought != true }
            .compactMap(\.text)
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw AICoachingError.emptyResponse }
        return text
    }

    /// Maps HTTP failures to typed errors without surfacing the raw
    /// provider payload. 429 carries the retry hint when Google sends
    /// one (`Retry-After` header or `retryDelay` in the error details).
    static func throwIfError(data: Data, response: HTTPURLResponse, modelID: String) throws {
        switch response.statusCode {
        case 200...299:
            return
        case 429:
            throw AICoachingError.quotaExceeded(
                retryAfterSeconds: retryAfterSeconds(data: data, response: response)
            )
        case 404:
            throw AICoachingError.modelUnavailable(modelID: modelID)
        case 400, 401, 403:
            // Key problems surface as 400 API_KEY_INVALID or 403; a 400
            // about the model name is reported as modelUnavailable so the
            // user fixes the right field.
            if errorMessage(data).localizedCaseInsensitiveContains("model") {
                throw AICoachingError.modelUnavailable(modelID: modelID)
            }
            throw AICoachingError.invalidAPIKey
        default:
            throw AICoachingError.server(statusCode: response.statusCode)
        }
    }

    /// Upper bound for a surfaced retry hint (1 hour). The value is
    /// provider-controlled and ends up in UI copy/countdowns: negative,
    /// non-finite or absurd values (`Retry-After: 999999999`,
    /// `retryDelay: "1e30s"` — the latter also overflowed `Int(...)`)
    /// are clamped or dropped instead of trusted.
    static let maximumRetryAfterSeconds = 3_600

    static func retryAfterSeconds(data: Data, response: HTTPURLResponse) -> Int? {
        if let header = response.value(forHTTPHeaderField: "Retry-After"),
           let seconds = Int(header.trimmingCharacters(in: .whitespaces)),
           seconds >= 0 {
            return min(seconds, Self.maximumRetryAfterSeconds)
        }
        guard let decoded = try? JSONDecoder().decode(ErrorResponse.self, from: data),
              let delay = decoded.error?.details?.compactMap(\.retryDelay).first
        else {
            return nil
        }
        // Google sends durations like "32s" or "1.5s".
        let numeric = delay.hasSuffix("s") ? String(delay.dropLast()) : delay
        guard let seconds = Double(numeric), seconds.isFinite, seconds >= 0 else {
            return nil
        }
        // Clamp as Double first: Int(1e30) would trap before min() ran.
        return Int(min(seconds.rounded(.up), Double(Self.maximumRetryAfterSeconds)))
    }

    private static func errorMessage(_ data: Data) -> String {
        let decoded = try? JSONDecoder().decode(ErrorResponse.self, from: data)
        return decoded?.error?.message ?? ""
    }
}

// MARK: - Wire DTOs

private struct GenerateContentBody: Encodable {
    struct Content: Encodable {
        var role: String? = nil
        let parts: [Part]
    }

    struct Part: Encodable {
        let text: String
    }

    struct GenerationConfig: Encodable {
        let maxOutputTokens: Int
    }

    let systemInstruction: Content
    let contents: [Content]
    let generationConfig: GenerationConfig
}

private struct GenerateContentResponse: Decodable {
    struct PromptFeedback: Decodable {
        let blockReason: String?
    }

    struct Candidate: Decodable {
        struct Content: Decodable {
            struct Part: Decodable {
                let text: String?
                let thought: Bool?
            }

            let parts: [Part]?
        }

        let content: Content?
        let finishReason: String?
    }

    let candidates: [Candidate]?
    let promptFeedback: PromptFeedback?
}

private struct ErrorResponse: Decodable {
    struct APIError: Decodable {
        struct Detail: Decodable {
            let retryDelay: String?
        }

        let message: String?
        let status: String?
        let details: [Detail]?
    }

    let error: APIError?
}
