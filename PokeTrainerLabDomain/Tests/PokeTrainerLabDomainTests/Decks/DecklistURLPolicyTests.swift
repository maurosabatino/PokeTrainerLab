import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class DecklistURLPolicyTests {
    private func assertRejected(_ string: String) {
        let url = URL(string: string)
        #expect(url != nil, Comment(rawValue: string))
        #expect(throws: (any Error).self, Comment(rawValue: string)) { _ = try DecklistURLPolicy.validate(url!) }
    }

    @Test
    func testPublicHTTPSDecklistURLIsAccepted() throws {
        try DecklistURLPolicy.validate(URL(string: "https://example.com/deck/123")!)
        try DecklistURLPolicy.validate(URL(string: "https://limitlesstcg.com/decks/1")!)
        try DecklistURLPolicy.validate(URL(string: "https://8.8.8.8/deck")!)
    }

    @Test
    func testNonHTTPSAndCredentialsAndCustomPortAreRejected() {
        assertRejected("http://example.com/deck")
        assertRejected("https://user:pass@example.com/deck")
        assertRejected("https://example.com:8443/deck")
        assertRejected("file:///etc/passwd")
    }

    @Test
    func testLocalAndPrivateTargetsAreRejected() {
        for target in [
            "https://localhost/deck", "https://printer.local/deck",
            "https://nas.internal/deck", "https://router/deck",
            "https://127.0.0.1/deck", "https://10.0.0.5/deck",
            "https://192.168.1.1/deck", "https://172.16.0.9/deck",
            "https://169.254.1.1/deck", "https://[::1]/deck",
            "https://[fe80::1]/deck", "https://2130706433/deck",
            "https://0177.0.0.1/deck", "https://0.0.0.0/deck"
        ] {
            assertRejected(target)
        }
    }

    @Test
    func testTrailingDotDoesNotBypassLocalChecks() throws {
        // Public FQDN with root dot stays legitimate.
        try DecklistURLPolicy.validate(URL(string: "https://example.com./deck")!)
        for target in [
            "https://localhost./deck", "https://printer.local./deck",
            "https://127.0.0.1./deck", "https://example.com../deck",
            "https://.example.com/deck", "https://exa_mple.com/deck"
        ] {
            assertRejected(target)
        }
    }

    @Test
    func testNumericShorthandAndAmbiguousEncodingsAreRejected() {
        for target in [
            "https://127.1/deck", "https://127.0.1/deck",
            "https://10.1/deck", "https://192.168.1/deck",
            "https://0x7f.1/deck", "https://0x7f.0.0.1/deck",
            "https://0x7f000001/deck", "https://0177.1/deck",
            "https://1.2.3.4.5/deck", "https://999.1.1.1/deck",
            "https://123456/deck"
        ] {
            assertRejected(target)
        }
    }

    @Test
    func testIPv6MappedExpandedAndEmbeddingFormsAreRejected() throws {
        // Public IPv6 stays legitimate, compressed or expanded.
        try DecklistURLPolicy.validate(
            URL(string: "https://[2606:4700:4700::1111]/deck")!
        )
        try DecklistURLPolicy.validate(
            URL(string: "https://[2606:4700:4700:0:0:0:0:1111]/deck")!
        )
        for target in [
            "https://[::ffff:127.0.0.1]/deck",
            "https://[::ffff:7f00:1]/deck",
            "https://[0:0:0:0:0:ffff:7f00:0001]/deck",
            "https://[::ffff:0a00:0001]/deck",
            "https://[::127.0.0.1]/deck",
            "https://[::7f00:1]/deck",
            "https://[0:0:0:0:0:0:0:1]/deck",
            "https://[0:0:0:0:0:0:0:0]/deck",
            "https://[fe80:0:0:0:0:0:0:1]/deck",
            "https://[fd00:0:0:0:0:0:0:1]/deck",
            "https://[64:ff9b::7f00:1]/deck",
            "https://[64:ff9b::127.0.0.1]/deck",
            "https://[64:ff9b:1::1]/deck",
            "https://[2002:7f00:1::]/deck",
            "https://[2001:0:7f00:1::]/deck",
            "https://[2001:db8::1]/deck",
            "https://[ff02::1]/deck"
        ] {
            assertRejected(target)
        }
    }
}
