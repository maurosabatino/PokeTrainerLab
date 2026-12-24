import Foundation
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLabData

/// Fake transport: records the request, returns a canned response.
/// No live network, no real key.
private final class FakeTransport: CoachingHTTPTransport, @unchecked Sendable {
    private(set) var lastRequest: URLRequest?
    var statusCode = 200
    var body = Data()

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        lastRequest = request
        let response = HTTPURLResponse(
            url: request.url ?? URL(fileURLWithPath: "/"),
            statusCode: statusCode, httpVersion: nil, headerFields: nil
        )
        return (body, try #require(response))
    }
}

@Suite(.serialized)
final class GeminiCoachingProviderTests {
    private let request = AICoachingRequest(
        modelID: "gemini-3.5-flash-lite",
        systemPrompt: "system", userPrompt: "user"
    )

    @Test
    func testGenerateSendsKeyOnlyInHeaderAndParsesTextParts() async throws {
        let transport = FakeTransport()
        transport.body = Data("""
        {"candidates":[{"content":{"role":"model","parts":[
          {"text":"thinking","thought":true},
          {"text":"First line. "},
          {"text":"Second line."}
        ]},"finishReason":"STOP"}]}
        """.utf8)
        let provider = GeminiCoachingProvider(transport: transport)

        let response = try await provider.generate(request, apiKey: "test-key-123")

        #expect((response.text) == "First line. Second line.")
        let sent = try #require(transport.lastRequest)
        #expect((sent.value(forHTTPHeaderField: "x-goog-api-key")) == "test-key-123")
        #expect(!(sent.url?.absoluteString.contains("test-key-123") ?? true))
        #expect(sent.url?.absoluteString.hasSuffix(
            "/v1beta/models/gemini-3.5-flash-lite:generateContent"
        ) ?? false)
        let body = try #require(sent.httpBody)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["systemInstruction"] != nil)
        #expect(json["contents"] != nil)
        #expect(!(String(decoding: body, as: UTF8.self).contains("test-key-123")))
    }

    @Test
    func testQuotaErrorMaps429WithRetryDelay() async {
        let transport = FakeTransport()
        transport.statusCode = 429
        transport.body = Data("""
        {"error":{"code":429,"message":"quota","status":"RESOURCE_EXHAUSTED",
        "details":[{"@type":"type.googleapis.com/google.rpc.RetryInfo",
        "retryDelay":"32s"}]}}
        """.utf8)
        let provider = GeminiCoachingProvider(transport: transport)

        do {
            _ = try await provider.generate(request, apiKey: "k")
            Issue.record(Comment(rawValue: "expected quota error"))
        } catch let error as AICoachingError {
            #expect(error == .quotaExceeded(retryAfterSeconds: 32))
        } catch {
            Issue.record(Comment(rawValue: "unexpected error \(error)"))
        }
    }

    @Test
    func testInvalidKeyAndUnknownModelAreDistinct() async {
        let keyTransport = FakeTransport()
        keyTransport.statusCode = 400
        keyTransport.body = Data(
            #"{"error":{"message":"API key not valid","status":"INVALID_ARGUMENT"}}"#.utf8
        )
        do {
            _ = try await GeminiCoachingProvider(transport: keyTransport)
                .validateConnection(modelID: "gemini-3.5-flash-lite", apiKey: "bad")
            Issue.record(Comment(rawValue: "expected invalid key"))
        } catch let error as AICoachingError {
            #expect(error == .invalidAPIKey)
        } catch {
            Issue.record(Comment(rawValue: "unexpected error \(error)"))
        }

        let modelTransport = FakeTransport()
        modelTransport.statusCode = 404
        modelTransport.body = Data(
            #"{"error":{"message":"model not found","status":"NOT_FOUND"}}"#.utf8
        )
        do {
            _ = try await GeminiCoachingProvider(transport: modelTransport)
                .validateConnection(modelID: "no-such-model", apiKey: "k")
            Issue.record(Comment(rawValue: "expected model unavailable"))
        } catch let error as AICoachingError {
            #expect(error == .modelUnavailable(modelID: "no-such-model"))
        } catch {
            Issue.record(Comment(rawValue: "unexpected error \(error)"))
        }
    }

    @Test
    func testBlockedAndEmptyResponsesAreTypedErrors() {
        #expect() { _ = try GeminiCoachingProvider.parseGeneratedText(Data(
            #"{"promptFeedback":{"blockReason":"SAFETY"}}"#.utf8
        )) } throws: { error in
            #expect((error as? AICoachingError) == .blocked)
            return true
        }
        #expect() { _ = try GeminiCoachingProvider.parseGeneratedText(Data(
            #"{"candidates":[]}"#.utf8
        )) } throws: { error in
            #expect((error as? AICoachingError) == .emptyResponse)
            return true
        }
        #expect() { _ = try GeminiCoachingProvider.parseGeneratedText(Data(
            "not json".utf8
        )) } throws: { error in
            #expect((error as? AICoachingError) == .invalidResponse)
            return true
        }
    }

    @Test
    func testEmptyKeyNeverReachesTransport() async {
        let transport = FakeTransport()
        do {
            _ = try await GeminiCoachingProvider(transport: transport)
                .generate(request, apiKey: "  ")
            Issue.record(Comment(rawValue: "expected not configured"))
        } catch let error as AICoachingError {
            #expect(error == .notConfigured)
            #expect((transport.lastRequest) == nil)
        } catch {
            Issue.record(Comment(rawValue: "unexpected error \(error)"))
        }
    }

    @Test
    func testRetryHintIsClampedAndAbsurdValuesDropped() async {
        // Header form: clamped to one hour, negative dropped.
        for (header, expected) in [("999999999", 3_600), ("-5", nil), ("45", 45)] {
            let response = HTTPURLResponse(
                url: URL(string: "https://generativelanguage.googleapis.com")!,
                statusCode: 429, httpVersion: nil,
                headerFields: ["Retry-After": header]
            )!
            #expect((GeminiCoachingProvider.retryAfterSeconds(data: Data(), response: response)) == expected, Comment(rawValue: "Retry-After: \(header)"))
        }
        // Body form: huge durations clamp without Int overflow trapping,
        // negative/non-finite are dropped.
        for (delay, expected) in [
            ("1e30s", 3_600), ("-3s", nil), ("inf s", nil), ("1.5s", 2)
        ] {
            let body = Data(
                "{\"error\":{\"details\":[{\"retryDelay\":\"\(delay)\"}]}}".utf8
            )
            let response = HTTPURLResponse(
                url: URL(string: "https://generativelanguage.googleapis.com")!,
                statusCode: 429, httpVersion: nil, headerFields: nil
            )!
            #expect((GeminiCoachingProvider.retryAfterSeconds(data: body, response: response)) == expected, Comment(rawValue: "retryDelay: \(delay)"))
        }
    }

    @Test
    func testOversizedKeyNeverReachesTransport() async {
        let transport = FakeTransport()
        do {
            _ = try await GeminiCoachingProvider(transport: transport)
                .generate(request, apiKey: String(repeating: "k", count: 513))
            Issue.record(Comment(rawValue: "expected not configured"))
        } catch let error as AICoachingError {
            #expect(error == .notConfigured)
            #expect((transport.lastRequest) == nil)
        } catch {
            Issue.record(Comment(rawValue: "unexpected error \(error)"))
        }
    }
}
