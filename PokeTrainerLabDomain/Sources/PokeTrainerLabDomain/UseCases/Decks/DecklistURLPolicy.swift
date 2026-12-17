import Foundation

/// SSRF guard for user-pasted decklist URLs. The URL is user-chosen, but a
/// shared link must not turn the app into a probe of the local network:
/// HTTPS only, default port only, no embedded credentials, and no
/// loopback/private/link-local/reserved IP literals or local hostnames.
/// DNS rebinding to a private address cannot be fully excluded without
/// resolving and pinning addresses; that residual risk is documented in
/// Docs/architecture/security-audit.md and bounded by HTTPS + size cap.
public enum DecklistURLPolicy {
    public static func validate(_ url: URL) throws {
        guard url.scheme?.lowercased() == "https" else {
            throw DecklistURLFetchError.unsupportedScheme
        }
        guard url.user == nil, url.password == nil,
              let host = url.host?.lowercased(), !host.isEmpty,
              url.port == nil || url.port == 443
        else {
            throw DecklistURLFetchError.invalidURL
        }
        guard !isLocalHostname(host), !isNonPublicIPLiteral(host) else {
            throw DecklistURLFetchError.invalidURL
        }
    }

    static func isLocalHostname(_ host: String) -> Bool {
        host == "localhost"
            || host.hasSuffix(".localhost")
            || host.hasSuffix(".local")
            || host.hasSuffix(".internal")
            || host.hasSuffix(".home.arpa")
            || !host.contains(".")
    }

    static func isNonPublicIPLiteral(_ host: String) -> Bool {
        if host.contains(":") { return isNonPublicIPv6(host) }
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        // Single-integer / hex IP encodings (2130706433, 0x7f000001).
        if parts.count == 1, host.allSatisfy({ $0.isNumber }) || host.hasPrefix("0x") {
            return true
        }
        guard parts.count == 4 else { return false }
        var octets: [Int] = []
        for part in parts {
            // Leading zeros are octal in some resolvers: reject ambiguity.
            if part.count > 1, part.hasPrefix("0") { return true }
            guard let value = Int(part), (0...255).contains(value) else { return true }
            octets.append(value)
        }
        let (a, b) = (octets[0], octets[1])
        return a == 0 || a == 10 || a == 127
            || (a == 100 && (64...127).contains(b))
            || (a == 169 && b == 254)
            || (a == 172 && (16...31).contains(b))
            || (a == 192 && b == 0)
            || (a == 192 && b == 168)
            || (a == 198 && (b == 18 || b == 19 || b == 51))
            || (a == 203 && b == 0)
            || a >= 224
    }

    private static func isNonPublicIPv6(_ host: String) -> Bool {
        let normalized = host.lowercased()
        if normalized == "::" || normalized == "::1" { return true }
        if normalized.hasPrefix("fe8") || normalized.hasPrefix("fe9")
            || normalized.hasPrefix("fea") || normalized.hasPrefix("feb") {
            return true
        }
        if normalized.hasPrefix("fc") || normalized.hasPrefix("fd") { return true }
        if normalized.hasPrefix("ff") { return true }
        // IPv4-mapped/compatible forms embed the IPv4 checks above.
        if let last = normalized.split(separator: ":").last, last.contains(".") {
            return isNonPublicIPLiteral(String(last))
        }
        return false
    }
}
