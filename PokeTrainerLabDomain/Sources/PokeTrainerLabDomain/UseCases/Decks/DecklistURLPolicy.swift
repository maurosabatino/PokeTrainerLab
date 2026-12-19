import Foundation

/// SSRF guard for user-pasted decklist URLs. The URL is user-chosen, but a
/// shared link must not turn the app into a probe of the local network:
/// HTTPS only, default port only, no embedded credentials, and no
/// loopback/private/link-local/reserved IP literals or local hostnames.
/// DNS rebinding to a private address cannot be fully excluded without
/// resolving and pinning addresses; that residual risk is documented in
/// Docs/architecture/security-audit.md and bounded by HTTPS + size cap.
///
/// Literal parsing is deliberately stricter than the system resolver:
/// forms some resolvers accept but a dotted-quad check would wave
/// through are rejected outright instead of interpreted — trailing-dot
/// hosts (`localhost.`, `127.0.0.1.`), numeric shorthand (`127.1`,
/// `127.0.1`), single-integer/hex/octal encodings (`2130706433`,
/// `0x7f.1`, `0177.0.0.1`), and IPv6 spellings that embed an IPv4
/// address in hex (`::ffff:7f00:1`, expanded `0:0:0:0:0:ffff:7f00:1`,
/// NAT64 `64:ff9b::7f00:1`, 6to4 `2002:7f00:1::`).
public enum DecklistURLPolicy {
    public static func validate(_ url: URL) throws {
        guard url.scheme?.lowercased() == "https" else {
            throw DecklistURLFetchError.unsupportedScheme
        }
        guard url.user == nil, url.password == nil,
              let rawHost = url.host?.lowercased(), !rawHost.isEmpty,
              url.port == nil || url.port == 443
        else {
            throw DecklistURLFetchError.invalidURL
        }
        // Percent-escapes, underscores, zone ids (`fe80::1%en0`) and
        // empty labels (`a..b`, `.example.com`) are never legitimate
        // decklist hosts; some resolvers decode/normalise them into a
        // different target than the one checked here.
        guard !rawHost.contains("%"), !rawHost.contains("_"),
              !rawHost.contains(".."), !rawHost.hasPrefix(".")
        else {
            throw DecklistURLFetchError.invalidURL
        }
        let host = normalizedHost(rawHost)
        guard !host.isEmpty, !isLocalHostname(host), !isNonPublicIPLiteral(host) else {
            throw DecklistURLFetchError.invalidURL
        }
    }

    /// One trailing root dot is the same host (`example.com.`), so it
    /// is stripped before every check instead of bypassing them
    /// (`localhost.` is still localhost, `127.0.0.1.` still loopback).
    /// A second trailing dot leaves an empty label and is rejected by
    /// the `..` guard in `validate`.
    static func normalizedHost(_ host: String) -> String {
        host.hasSuffix(".") ? String(host.dropLast()) : host
    }

    static func isLocalHostname(_ host: String) -> Bool {
        let host = normalizedHost(host)
        return host == "localhost"
            || host.hasSuffix(".localhost")
            || host.hasSuffix(".local")
            || host.hasSuffix(".internal")
            || host.hasSuffix(".home.arpa")
            || !host.contains(".")
    }

    static func isNonPublicIPLiteral(_ host: String) -> Bool {
        let host = normalizedHost(host.lowercased())
        if host.contains(":") { return isNonPublicIPv6(host) }
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        // Anything made only of numeric labels is an IP-literal attempt
        // (a real hostname cannot end in a numeric label). Only the
        // canonical dotted quad is interpreted; shorthand (`127.1`),
        // single-integer (`2130706433`) and hex/octal spellings
        // (`0x7f.1`, `0177.0.0.1`) are rejected, not decoded.
        guard parts.allSatisfy(isNumericLabel) else { return false }
        guard parts.count == 4 else { return true }
        var octets: [Int] = []
        for part in parts {
            if part.count > 1, part.hasPrefix("0") { return true }
            guard let value = Int(part), (0...255).contains(value) else { return true }
            octets.append(value)
        }
        return isNonPublicIPv4(octets)
    }

    /// Decimal or `0x`-hex label, non-empty.
    private static func isNumericLabel(_ part: Substring) -> Bool {
        if part.hasPrefix("0x") {
            let hex = part.dropFirst(2)
            return !hex.isEmpty && hex.allSatisfy(\.isHexDigit)
        }
        return !part.isEmpty && part.allSatisfy(\.isNumber)
    }

    private static func isNonPublicIPv4(_ octets: [Int]) -> Bool {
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

    /// Full IPv6 parse into eight 16-bit groups, so compressed,
    /// expanded and IPv4-embedding spellings of the same address are
    /// classified identically. Unparseable colon-hosts are rejected.
    private static func isNonPublicIPv6(_ host: String) -> Bool {
        guard let groups = parseIPv6(host) else { return true }
        let first = groups[0]
        // Unspecified / loopback, in any spelling.
        if groups.allSatisfy({ $0 == 0 }) { return true }
        if groups.dropLast().allSatisfy({ $0 == 0 }), groups[7] == 1 { return true }
        // Link-local fe80::/10, site-local fec0::/10 (deprecated),
        // unique-local fc00::/7, multicast ff00::/8.
        if first & 0xffc0 == 0xfe80 || first & 0xffc0 == 0xfec0 { return true }
        if first & 0xfe00 == 0xfc00 { return true }
        if first & 0xff00 == 0xff00 { return true }
        // Documentation 2001:db8::/32, discard-only 100::/64.
        if first == 0x2001, groups[1] == 0x0db8 { return true }
        if first == 0x0100, groups[1] == 0, groups[2] == 0, groups[3] == 0 {
            return true
        }
        // Teredo 2001:0000::/32 embeds (obfuscated) IPv4: reject whole.
        if first == 0x2001, groups[1] == 0 { return true }
        // IPv4-mapped ::ffff:a.b.c.d and IPv4-compatible ::a.b.c.d,
        // dotted or hex (`::ffff:7f00:1`), compressed or expanded.
        if groups[0..<5].allSatisfy({ $0 == 0 }),
           groups[5] == 0xffff || groups[5] == 0 {
            return isNonPublicIPv4(embeddedIPv4(groups[6], groups[7]))
        }
        // IPv4-translated ::ffff:0:a.b.c.d (SIIT): same embedding,
        // one group earlier.
        if groups[0..<4].allSatisfy({ $0 == 0 }),
           groups[4] == 0xffff, groups[5] == 0 {
            return isNonPublicIPv4(embeddedIPv4(groups[6], groups[7]))
        }
        // NAT64 well-known 64:ff9b::/96: the last 32 bits are the
        // IPv4 target. Local-use 64:ff9b:1::/48 embeds it split
        // across the address, so it is rejected whole.
        if first == 0x0064, groups[1] == 0xff9b {
            if groups[2] == 1 { return true }
            if groups[2] == 0 {
                return isNonPublicIPv4(embeddedIPv4(groups[6], groups[7]))
            }
        }
        // 6to4 2002::/16: groups[1...2] are the IPv4 relay/target.
        if first == 0x2002 {
            return isNonPublicIPv4(embeddedIPv4(groups[1], groups[2]))
        }
        return false
    }

    private static func embeddedIPv4(_ high: UInt16, _ low: UInt16) -> [Int] {
        [Int(high >> 8), Int(high & 0xff), Int(low >> 8), Int(low & 0xff)]
    }

    /// Parses `::` compression and a dotted-quad tail. Returns nil for
    /// anything malformed (wrong group count, bad hex, bad tail).
    private static func parseIPv6(_ host: String) -> [UInt16]? {
        var text = host
        // Dotted tail counts as two groups: rewrite it as hex first.
        if text.contains(".") {
            guard let lastColon = text.lastIndex(of: ":") else { return nil }
            let tail = text[text.index(after: lastColon)...]
            let octets = tail.split(separator: ".", omittingEmptySubsequences: false)
            guard octets.count == 4 else { return nil }
            var values: [UInt16] = []
            for octet in octets {
                if octet.count > 1, octet.hasPrefix("0") { return nil }
                guard let value = UInt16(octet), value <= 255 else { return nil }
                values.append(value)
            }
            let high = (values[0] << 8) | values[1]
            let low = (values[2] << 8) | values[3]
            text = String(text[...lastColon])
                + String(high, radix: 16) + ":" + String(low, radix: 16)
        }
        let halves = text.components(separatedBy: "::")
        guard halves.count <= 2 else { return nil }
        func parseGroups(_ part: String) -> [UInt16]? {
            if part.isEmpty { return [] }
            var groups: [UInt16] = []
            for piece in part.split(separator: ":", omittingEmptySubsequences: false) {
                guard (1...4).contains(piece.count),
                      piece.allSatisfy(\.isHexDigit),
                      let value = UInt16(piece, radix: 16)
                else { return nil }
                groups.append(value)
            }
            return groups
        }
        if halves.count == 2 {
            guard let head = parseGroups(halves[0]),
                  let tail = parseGroups(halves[1]),
                  head.count + tail.count < 8
            else { return nil }
            return head
                + Array(repeating: 0, count: 8 - head.count - tail.count)
                + tail
        }
        guard let groups = parseGroups(text), groups.count == 8 else { return nil }
        return groups
    }
}
