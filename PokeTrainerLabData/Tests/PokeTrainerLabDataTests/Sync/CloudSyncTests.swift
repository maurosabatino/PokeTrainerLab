import Foundation
import Testing
import PokeTrainerLabDomain
@testable import PokeTrainerLabData

@Suite(.serialized)
final class CloudSyncTests {
    @Test
    func test_noOpProvider_isAvailableReturnsFalse() async {
        let available = await NoOpCloudSyncProvider().isAvailable()
        #expect(!available)
    }

    @Test
    func test_noOpProvider_pullReturnsEmpty() async throws {
        let pulled = try await NoOpCloudSyncProvider().pullOwnership()
        #expect(pulled.isEmpty)
    }

    @Test
    func test_noOpProvider_pushDoesNotThrow() async throws {
        try await NoOpCloudSyncProvider().pushOwnership([
            CardOwnership(variantID: "sv10-001_en-US", copiesCount: 2)
        ])
    }
}
