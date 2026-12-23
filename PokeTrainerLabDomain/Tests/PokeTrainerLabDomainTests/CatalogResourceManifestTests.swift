import CryptoKit
import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class CatalogResourceManifestTests {
    @Test
    func testRealDomainBundle() throws {
        let manifest = try CatalogResourceManifest.validateDomainBundle()
        #expect((manifest.resources.count) == 2)
        #expect(!(manifest.completeGlobalCatalog))
    }

    @Test
    func testTamperedAndMissingResourcesRejected() throws {
        let names = "PokedexSpeciesNames.json"
        let crosswalk = "dex-import-crosswalk-v1.json"
        let source: [String: Data] = [names: Data("{\"en\":{\"1\":\"A\"}}".utf8),
                                      crosswalk: Data("{\"schemaVersion\":1,\"entries\":{},\"sourceSHA256\":{},\"source\":\"s\",\"revision\":\"r\"}".utf8)]
        let entries = source.map { name, bytes in
            CatalogResourceManifest.Resource(path: name, bundleName: name,
                                             schema: name == names ? "speciesNames" : "dexCrosswalk", schemaVersion: 1,
                                             kind: "index", size: bytes.count,
                                             sha256: SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined())
        }
        let manifest = CatalogResourceManifest(schemaVersion: 1, bundle: "PokeTrainerLabDomain", completeGlobalCatalog: false, resources: entries)
        let actual = Set(source.keys)
        #expect(throws: Never.self) { _ = try manifest.validate(expectedBundle: "PokeTrainerLabDomain", actualNames: actual) { source[$0]! } }
        #expect(throws: (any Error).self) { _ = try manifest.validate(expectedBundle: "PokeTrainerLabDomain", actualNames: [names]) { source[$0]! } }
        #expect(throws: (any Error).self) { _ = try manifest.validate(expectedBundle: "PokeTrainerLabDomain", actualNames: actual) { name in
            name == names ? Data("{\"en\":{\"1\":\"B\"}}".utf8) : source[name]!
        } }
    }
}
