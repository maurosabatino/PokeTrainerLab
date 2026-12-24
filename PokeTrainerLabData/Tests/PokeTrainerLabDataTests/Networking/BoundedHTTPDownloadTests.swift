import Foundation
import Testing
@testable import PokeTrainerLabData

/// Streaming cap + redirect policy + ephemeral session shape, against a
/// stubbed `URLSession` (no live network).
@Suite(.serialized)
final class BoundedHTTPDownloadTests {
    private var session: URLSession!

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [BoundedFixtureProtocol.self]
        session = URLSession(configuration: config)
        BoundedFixtureProtocol.reset()
    }

    deinit {
        session.invalidateAndCancel()
    }

    private func download(
        _ string: String, maximumBytes: Int = 1_024,
        policy: BoundedHTTPRedirectPolicy = .sameHostHTTPS
    ) async throws -> (Data, HTTPURLResponse) {
        try await BoundedHTTPDownload.data(
            session: session,
            request: URLRequest(url: #require(URL(string: string))),
            maximumBytes: maximumBytes,
            redirectPolicy: policy
        )
    }

    @Test
    func testBodyOverCapIsAbortedWhileStreaming() async {
        do {
            _ = try await download("https://api.example.com/big", maximumBytes: 1_024)
            Issue.record(Comment(rawValue: "expected responseTooLarge"))
        } catch let error as BoundedHTTPDownloadError {
            #expect(error == .responseTooLarge(limitBytes: 1_024))
        } catch {
            Issue.record(Comment(rawValue: "unexpected error \(error)"))
        }
    }

    @Test
    func testBodyUnderCapIsReturnedWhole() async throws {
        let (data, response) = try await download("https://api.example.com/ok")
        #expect(String(decoding: data, as: UTF8.self) == "ok")
        #expect((response.statusCode) == 200)
    }

    /// The credential-leak case: a 3xx to another host must not be
    /// followed (custom headers would be replayed there). The 302
    /// itself surfaces and the other host is never requested.
    @Test
    func testCrossHostRedirectIsNotFollowed() async throws {
        let (_, response) = try await download(
            "https://api.example.com/redirect-cross"
        )
        #expect((response.statusCode) == 302)
        #expect((BoundedFixtureProtocol.requestedHosts) == ["api.example.com"])
    }

    @Test
    func testSameHostHTTPSRedirectIsFollowed() async throws {
        let (data, response) = try await download(
            "https://api.example.com/redirect-same"
        )
        #expect((response.statusCode) == 200)
        #expect(String(decoding: data, as: UTF8.self) == "ok")
    }

    @Test
    func testDowngradeRedirectIsNotFollowed() async throws {
        let (_, response) = try await download(
            "https://api.example.com/redirect-downgrade"
        )
        #expect((response.statusCode) == 302)
        #expect((BoundedFixtureProtocol.requestedHosts) == ["api.example.com"])
    }

    @Test
    func testNonHTTPSInitialURLIsRejectedBeforeAnyRequest() async {
        do {
            _ = try await download("http://api.example.com/ok")
            Issue.record(Comment(rawValue: "expected redirectRejected"))
        } catch let error as BoundedHTTPDownloadError {
            #expect(error == .redirectRejected)
        } catch {
            Issue.record(Comment(rawValue: "unexpected error \(error)"))
        }
        #expect(BoundedFixtureProtocol.requestedHosts.isEmpty)
    }

    @Test
    func testRedirectPolicyHostComparison() throws {
        let policy = BoundedHTTPRedirectPolicy.sameHostHTTPS
        let original = try #require(URL(string: "https://api.example.com/v2"))
        #expect(BoundedHTTPRedirectPolicy.noRedirectHTTPS.allowsInitial(original))
        #expect(!BoundedHTTPRedirectPolicy.noRedirectHTTPS.allowsRedirect(from: original, to: original))
        #expect(policy.allowsRedirect(
            from: original, to: try #require(URL(string: "https://api.example.com/other"))
        ))
        // Case and one trailing root dot are the same host.
        #expect(policy.allowsRedirect(
            from: original, to: try #require(URL(string: "https://API.example.com./other"))
        ))
        #expect(!(policy.allowsRedirect(
            from: original, to: try #require(URL(string: "https://evil.example.com/other"))
        )))
        #expect(!(policy.allowsRedirect(
            from: original, to: try #require(URL(string: "https://api.example.com.evil.com/"))
        )))
        #expect(!(policy.allowsRedirect(
            from: original, to: try #require(URL(string: "http://api.example.com/other"))
        )))
        #expect(!(policy.allowsRedirect(
            from: original,
            to: try #require(URL(string: "https://user:pass@api.example.com/other"))
        )))
        #expect(!(policy.allowsRedirect(
            from: original, to: try #require(URL(string: "https://api.example.com:8443/other"))
        )))
    }

    @Test
    func testEphemeralSessionHasBothTimeoutsAndNoCookieOrCacheStorage() {
        let session = BoundedHTTPDownload.ephemeralSession(
            timeoutForRequest: 11, timeoutForResource: 22
        )
        defer { session.invalidateAndCancel() }
        let config = session.configuration
        #expect((config.timeoutIntervalForRequest) == 11)
        #expect((config.timeoutIntervalForResource) == 22)
        #expect((config.httpCookieStorage) == nil)
        #expect(!(config.httpShouldSetCookies))
        #expect((config.urlCache) == nil)
        #expect(!(config.waitsForConnectivity))
    }
}

/// Serves canned bodies/redirects for `api.example.com`, recording the
/// host of every request that actually reaches the protocol.
private final class BoundedFixtureProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    private static var hosts: [String] = []

    static var requestedHosts: [String] {
        lock.lock()
        defer { lock.unlock() }
        return hosts
    }

    static func reset() {
        lock.lock()
        hosts = []
        lock.unlock()
    }

    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url else { return }
        Self.lock.lock()
        Self.hosts.append(url.host ?? "")
        Self.lock.unlock()

        switch url.path {
        case "/redirect-cross":
            redirect(to: "https://evil.example.com/steal", from: url)
        case "/redirect-same":
            redirect(to: "https://api.example.com/ok", from: url)
        case "/redirect-downgrade":
            redirect(to: "http://api.example.com/ok", from: url)
        case "/big":
            respond(url: url, status: 200, body: Data(repeating: 0x61, count: 10_000))
        default:
            respond(url: url, status: 200, body: Data("ok".utf8))
        }
    }

    private func respond(url: URL, status: Int, body: Data) {
        guard let response = HTTPURLResponse(
            url: url, statusCode: status, httpVersion: nil, headerFields: nil
        ) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    private func redirect(to target: String, from url: URL) {
        guard let targetURL = URL(string: target),
              let response = HTTPURLResponse(
                  url: url, statusCode: 302, httpVersion: nil,
                  headerFields: ["Location": target]
              )
        else { return }
        client?.urlProtocol(
            self, wasRedirectedTo: URLRequest(url: targetURL),
            redirectResponse: response
        )
    }
}
