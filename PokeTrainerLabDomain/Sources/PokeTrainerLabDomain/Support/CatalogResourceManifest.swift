import CoreFoundation
import CryptoKit
import Foundation

/// Portable integrity contract for a bundle of catalog artifacts. A valid
/// manifest describes local bytes, not upstream availability or full coverage.
public struct CatalogResourceManifest: Codable, Equatable, Sendable {
    public struct Resource: Codable, Equatable, Sendable {
        public let path: String
        public let bundleName: String
        public let schema: String
        public let schemaVersion: Int
        public let kind: String
        public let size: Int
        public let sha256: String
    }

    public let schemaVersion: Int
    public let bundle: String
    public let completeGlobalCatalog: Bool
    public let resources: [Resource]

    public static let filename = "catalog-resource-manifest-v1.json"

    /// Validate the Domain SPM resource bundle, identically on iOS and macOS.
    public static func validateDomainBundle() throws -> Self {
        try validate(bundle: .module, expectedBundle: "PokeTrainerLabDomain")
    }

    /// Explicit validation entry point; no implicit network or startup work.
    public static func validate(bundle: Bundle, expectedBundle: String) throws -> Self {
        guard let manifestURL = bundle.url(forResource: filename, withExtension: nil) else {
            throw CatalogResourceIntegrityError("Missing manifest in \(expectedBundle)")
        }
        let manifest = try JSONDecoder().decode(Self.self, from: Data(contentsOf: manifestURL))
        let urls = bundle.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? []
        let actualNames = Set(urls.compactMap { ($0 as URL).lastPathComponent }.filter { $0 != filename })
        try manifest.validate(expectedBundle: expectedBundle, actualNames: actualNames) { name in
            guard let url = bundle.url(forResource: name, withExtension: nil) else {
                throw CatalogResourceIntegrityError("Missing resource \(name)")
            }
            return try Data(contentsOf: url)
        }
        return manifest
    }

    /// Same validator works with a staged local/remote resource source in future.
    public func validate(expectedBundle: String, actualNames: Set<String>, read: (String) throws -> Data) throws {
        guard schemaVersion == 1, bundle == expectedBundle, !completeGlobalCatalog, !resources.isEmpty else {
            throw CatalogResourceIntegrityError("Unsupported manifest scope/version for \(expectedBundle)")
        }
        let names = Set(resources.map(\.bundleName))
        let required: Set<String>
        switch expectedBundle {
        case "PokeTrainerLabDomain": required = ["PokedexSpeciesNames.json", "dex-import-crosswalk-v1.json"]
        case "PokeTrainerLabData":
            required = ["english-artwork-v1.json", "localized-artwork-v1.json", "catalog-repair-v1.json",
                        "malie-reprints-v1.json", "pocket-catalog-v1.json"]
            guard resources.contains(where: { $0.schema == "malieFinishes" }) else {
                throw CatalogResourceIntegrityError("Missing Malie finish resources")
            }
        default: throw CatalogResourceIntegrityError("Unknown bundle \(expectedBundle)")
        }
        guard required.isSubset(of: names) else { throw CatalogResourceIntegrityError("Missing required bundle resources") }
        guard names.count == resources.count, names == actualNames else {
            throw CatalogResourceIntegrityError("Missing, duplicate or unlisted bundle resources in \(expectedBundle)")
        }
        for entry in resources {
            let components = entry.path.split(separator: "/", omittingEmptySubsequences: false)
            guard !components.isEmpty, !components.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." }),
                  !entry.path.contains("\\"), components.last.map(String.init) == entry.bundleName,
                  entry.schemaVersion == 1, Self.matchesContract(entry, bundle: expectedBundle),
                  entry.size > 0 else {
                throw CatalogResourceIntegrityError("Invalid resource descriptor \(entry.path)")
            }
            let data = try read(entry.bundleName)
            let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            guard data.count == entry.size, digest == entry.sha256 else {
                throw CatalogResourceIntegrityError("Size/hash mismatch: \(entry.path)")
            }
            guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  Self.validSchema(entry.schema, object) else {
                throw CatalogResourceIntegrityError("Unsupported payload schema: \(entry.path)")
            }
        }
    }

    private static func matchesContract(_ entry: Resource, bundle: String) -> Bool {
        let expected: (String, String)?
        switch (bundle, entry.path) {
        case ("PokeTrainerLabDomain", "PokedexSpeciesNames.json"): expected = ("speciesNames", "index")
        case ("PokeTrainerLabDomain", "dex-import-crosswalk-v1.json"): expected = ("dexCrosswalk", "index")
        case ("PokeTrainerLabData", "english-artwork-v1.json"): expected = ("englishArtwork", "overlay")
        case ("PokeTrainerLabData", "localized-artwork-v1.json"): expected = ("localizedArtwork", "overlay")
        case ("PokeTrainerLabData", "catalog-repair-v1.json"): expected = ("catalogRepair", "overlay")
        case ("PokeTrainerLabData", "malie-reprints-v1.json"): expected = ("malieReprints", "index")
        case ("PokeTrainerLabData", "pocket-catalog-v1.json"): expected = ("pocketCatalog", "scopedSnapshot")
        default:
            if bundle == "PokeTrainerLabData", entry.path == "MalieFinishes/\(entry.bundleName)",
               entry.bundleName.hasPrefix("malie-finishes-"), entry.bundleName.hasSuffix(".json") {
                expected = ("malieFinishes", "overlay")
            } else { expected = nil }
        }
        return expected.map { entry.schema == $0.0 && entry.kind == $0.1 } ?? false
    }

    private static func validSchema(_ schema: String, _ root: [String: Any]) -> Bool {
        guard !root.isEmpty else { return false }
        let versioned = ["englishArtwork", "localizedArtwork", "catalogRepair", "pocketCatalog", "dexCrosswalk"]
        if versioned.contains(schema) {
            guard let n = root["schemaVersion"] as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(), n == 1 else { return false }
        }
        switch schema {
        case "englishArtwork":
            return root["entries"] is [String: String] && root["numericAliases"] is [String: String]
                && root["source"] is [String: Any] && root["ambiguousNumericKeys"] is [Any]
        case "localizedArtwork": return root["entries"] is [String: [String: String]] && root["evidence"] is [String: Any]
        case "catalogRepair": return root["cards"] is [String: [String]] && root["branding"] is [String: [String]]
                && (root["printings"] == nil || root["printings"] is [String: [String]])
        case "pocketCatalog": return root["sources"] is [String: Any] && root["sets"] is [[String: Any]]
        case "dexCrosswalk":
            return root["entries"] is [String: String] && root["sourceSHA256"] is [String: Any]
                && root["source"] is String && root["revision"] is String
        case "speciesNames": return root.values.allSatisfy { $0 is [String: String] }
        case "malieReprints":
            return root.values.allSatisfy { ($0 as? [String])?.count == 2 }
        case "malieFinishes":
            return root.values.allSatisfy { value in
                guard let row = value as? [Any], row.count == 3 else { return false }
                return row.allSatisfy { $0 is String || $0 is NSNull }
            }
        default: return false
        }
    }
}

public struct CatalogResourceIntegrityError: Error, CustomStringConvertible, Sendable {
    public let description: String
    public init(_ description: String) { self.description = description }
}
