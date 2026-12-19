import Foundation
import PokeTrainerLabDomain
import XCTest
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
        return (body, try XCTUnwrap(response))
    }
}

final class GeminiCoachingProviderTests: XCTestCase {
    private let request = AICoachingRequest(
        modelID: "gemini-3.5-flash-lite",
        systemPrompt: "system", userPrompt: "user"
    )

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

        XCTAssertEqual(response.text, "First line. Second line.")
        let sent = try XCTUnwrap(transport.lastRequest)
        XCTAssertEqual(sent.value(forHTTPHeaderField: "x-goog-api-key"), "test-key-123")
        XCTAssertFalse(sent.url?.absoluteString.contains("test-key-123") ?? true)
        XCTAssertTrue(
            sent.url?.absoluteString.hasSuffix(
                "/v1beta/models/gemini-3.5-flash-lite:generateContent"
            ) ?? false
        )
        let body = try XCTUnwrap(sent.httpBody)
        let json = try XCTUnwrap(
            JSONSerialization.jsonObject(with: body) as? [String: Any]
        )
        XCTAssertNotNil(json["systemInstruction"])
        XCTAssertNotNil(json["contents"])
        XCTAssertFalse(String(decoding: body, as: UTF8.self).contains("test-key-123"))
    }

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
            XCTFail("expected quota error")
        } catch let error as AICoachingError {
            XCTAssertEqual(error, .quotaExceeded(retryAfterSeconds: 32))
        } catch {
            XCTFail("unexpected error \(error)")
        }
    }

    func testInvalidKeyAndUnknownModelAreDistinct() async {
        let keyTransport = FakeTransport()
        keyTransport.statusCode = 400
        keyTransport.body = Data(
            #"{"error":{"message":"API key not valid","status":"INVALID_ARGUMENT"}}"#.utf8
        )
        do {
            _ = try await GeminiCoachingProvider(transport: keyTransport)
                .validateConnection(modelID: "gemini-3.5-flash-lite", apiKey: "bad")
            XCTFail("expected invalid key")
        } catch let error as AICoachingError {
            XCTAssertEqual(error, .invalidAPIKey)
        } catch {
            XCTFail("unexpected error \(error)")
        }

        let modelTransport = FakeTransport()
        modelTransport.statusCode = 404
        modelTransport.body = Data(
            #"{"error":{"message":"model not found","status":"NOT_FOUND"}}"#.utf8
        )
        do {
            _ = try await GeminiCoachingProvider(transport: modelTransport)
                .validateConnection(modelID: "no-such-model", apiKey: "k")
            XCTFail("expected model unavailable")
        } catch let error as AICoachingError {
            XCTAssertEqual(error, .modelUnavailable(modelID: "no-such-model"))
        } catch {
            XCTFail("unexpected error \(error)")
        }
    }

    func testBlockedAndEmptyResponsesAreTypedErrors() {
        XCTAssertThrowsError(try GeminiCoachingProvider.parseGeneratedText(Data(
            #"{"promptFeedback":{"blockReason":"SAFETY"}}"#.utf8
        ))) { error in
            XCTAssertEqual(error as? AICoachingError, .blocked)
        }
        XCTAssertThrowsError(try GeminiCoachingProvider.parseGeneratedText(Data(
            #"{"candidates":[]}"#.utf8
        ))) { error in
            XCTAssertEqual(error as? AICoachingError, .emptyResponse)
        }
        XCTAssertThrowsError(try GeminiCoachingProvider.parseGeneratedText(Data(
            "not json".utf8
        ))) { error in
            XCTAssertEqual(error as? AICoachingError, .invalidResponse)
        }
    }

    func testEmptyKeyNeverReachesTransport() async {
        let transport = FakeTransport()
        do {
            _ = try await GeminiCoachingProvider(transport: transport)
                .generate(request, apiKey: "  ")
            XCTFail("expected not configured")
        } catch let error as AICoachingError {
            XCTAssertEqual(error, .notConfigured)
            XCTAssertNil(transport.lastRequest)
        } catch {
            XCTFail("unexpected error \(error)")
        }
    }

    func testRetryHintIsClampedAndAbsurdValuesDropped() async {
        // Header form: clamped to one hour, negative dropped.
        for (header, expected) in [("999999999", 3_600), ("-5", nil), ("45", 45)] {
            let response = HTTPURLResponse(
                url: URL(string: "https://generativelanguage.googleapis.com")!,
                statusCode: 429, httpVersion: nil,
                headerFields: ["Retry-After": header]
            )!
            XCTAssertEqual(
                GeminiCoachingProvider.retryAfterSeconds(data: Data(), response: response),
                expected, "Retry-After: \(header)"
            )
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
            XCTAssertEqual(
                GeminiCoachingProvider.retryAfterSeconds(data: body, response: response),
                expected, "retryDelay: \(delay)"
            )
        }
    }

    func testOversizedKeyNeverReachesTransport() async {
        let transport = FakeTransport()
        do {
            _ = try await GeminiCoachingProvider(transport: transport)
                .generate(request, apiKey: String(repeating: "k", count: 513))
            XCTFail("expected not configured")
        } catch let error as AICoachingError {
            XCTAssertEqual(error, .notConfigured)
            XCTAssertNil(transport.lastRequest)
        } catch {
            XCTFail("unexpected error \(error)")
        }
    }
}
