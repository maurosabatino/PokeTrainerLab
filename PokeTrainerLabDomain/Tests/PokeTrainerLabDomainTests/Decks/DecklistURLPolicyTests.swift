import Foundation
import XCTest
@testable import PokeTrainerLabDomain

final class DecklistURLPolicyTests: XCTestCase {
    private func assertRejected(_ string: String) {
        let url = URL(string: string)
        XCTAssertNotNil(url, string)
        XCTAssertThrowsError(try DecklistURLPolicy.validate(url!), string)
    }

    func testPublicHTTPSDecklistURLIsAccepted() throws {
        try DecklistURLPolicy.validate(URL(string: "https://example.com/deck/123")!)
        try DecklistURLPolicy.validate(URL(string: "https://limitlesstcg.com/decks/1")!)
        try DecklistURLPolicy.validate(URL(string: "https://8.8.8.8/deck")!)
    }

    func testNonHTTPSAndCredentialsAndCustomPortAreRejected() {
        assertRejected("http://example.com/deck")
        assertRejected("https://user:pass@example.com/deck")
        assertRejected("https://example.com:8443/deck")
        assertRejected("file:///etc/passwd")
    }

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
}
