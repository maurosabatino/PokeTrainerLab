import XCTest
import PokeTrainerLabDomain
@testable import PokeTrainerLabData

final class CloudSyncTests: XCTestCase {
    func test_noOpProvider_isAvailableReturnsFalse() async {
        let available = await NoOpCloudSyncProvider().isAvailable()
        XCTAssertFalse(available)
    }

    func test_noOpProvider_pullReturnsEmpty() async throws {
        let pulled = try await NoOpCloudSyncProvider().pullOwnership()
        XCTAssertTrue(pulled.isEmpty)
    }

    func test_noOpProvider_pushDoesNotThrow() async throws {
        try await NoOpCloudSyncProvider().pushOwnership([
            CardOwnership(variantID: "sv10-001_en-US", copiesCount: 2)
        ])
    }
}
