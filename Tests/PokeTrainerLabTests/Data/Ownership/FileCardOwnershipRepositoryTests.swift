import XCTest
@testable import PokeTrainerLab

final class FileCardOwnershipRepositoryTests: XCTestCase {
    private var temporaryDirectory: URL!
    private var fileURL: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()

        temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                UUID().uuidString,
                isDirectory: true
            )

        fileURL = temporaryDirectory
            .appendingPathComponent(
                "Ownership",
                isDirectory: true
            )
            .appendingPathComponent("ownerships.json")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(
            at: temporaryDirectory
        )

        temporaryDirectory = nil
        fileURL = nil

        try super.tearDownWithError()
    }

    func test_ownerships_returnsEmptyArrayWhenFileDoesNotExist() async throws {
        let sut = FileCardOwnershipRepository(
            fileURL: fileURL
        )

        let ownerships = try await sut.ownerships()

        XCTAssertEqual(ownerships, [])
    }

    func test_save_persistsOwnership() async throws {
        let sut = FileCardOwnershipRepository(
            fileURL: fileURL
        )

        let ownership = CardOwnership(
            variantID: "me3_001_regular",
            copiesCount: 2
        )

        try await sut.save(ownership)

        let loadedOwnership = try await sut.ownership(
            for: "me3_001_regular"
        )

        XCTAssertEqual(loadedOwnership, ownership)
    }

    func test_save_replacesExistingOwnershipForSameVariant() async throws {
        let sut = FileCardOwnershipRepository(
            fileURL: fileURL
        )

        try await sut.save(
            CardOwnership(
                variantID: "me3_001_regular",
                copiesCount: 1
            )
        )

        let updatedOwnership = CardOwnership(
            variantID: "me3_001_regular",
            copiesCount: 4
        )

        try await sut.save(updatedOwnership)

        let ownerships = try await sut.ownerships()

        XCTAssertEqual(ownerships, [updatedOwnership])
    }

    func test_save_removesOwnershipWhenCopiesCountIsZero() async throws {
        let sut = FileCardOwnershipRepository(
            fileURL: fileURL
        )

        try await sut.save(
            CardOwnership(
                variantID: "me3_001_regular",
                copiesCount: 1
            )
        )

        try await sut.save(
            CardOwnership(
                variantID: "me3_001_regular",
                copiesCount: 0
            )
        )

        let ownerships = try await sut.ownerships()

        XCTAssertEqual(ownerships, [])
    }

    func test_save_removesOwnershipWhenCopiesCountIsNegative() async throws {
        let sut = FileCardOwnershipRepository(
            fileURL: fileURL
        )

        try await sut.save(
            CardOwnership(
                variantID: "me3_001_regular",
                copiesCount: 1
            )
        )

        try await sut.save(
            CardOwnership(
                variantID: "me3_001_regular",
                copiesCount: -10
            )
        )

        let ownerships = try await sut.ownerships()

        XCTAssertEqual(ownerships, [])
    }

    func test_deleteOwnership_removesOwnership() async throws {
        let sut = FileCardOwnershipRepository(
            fileURL: fileURL
        )

        try await sut.save(
            CardOwnership(
                variantID: "me3_001_regular",
                copiesCount: 1
            )
        )

        try await sut.deleteOwnership(
            for: "me3_001_regular"
        )

        let ownership = try await sut.ownership(
            for: "me3_001_regular"
        )

        XCTAssertNil(ownership)
    }

    func test_ownerships_areSortedByVariantID() async throws {
        let sut = FileCardOwnershipRepository(
            fileURL: fileURL
        )

        let second = CardOwnership(
            variantID: "me3_002_regular",
            copiesCount: 1
        )

        let first = CardOwnership(
            variantID: "me3_001_regular",
            copiesCount: 1
        )

        try await sut.save(second)
        try await sut.save(first)

        let ownerships = try await sut.ownerships()

        XCTAssertEqual(
            ownerships.map(\.variantID),
            [
                "me3_001_regular",
                "me3_002_regular"
            ]
        )
    }

    func test_ownerships_throwsWhenVersionIsUnsupported() async throws {
        let envelope = CardOwnershipStorageEnvelope(
            version: 999,
            ownerships: []
        )

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601

        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        try encoder
            .encode(envelope)
            .write(
                to: fileURL,
                options: .atomic
            )

        let sut = FileCardOwnershipRepository(
            fileURL: fileURL
        )

        do {
            _ = try await sut.ownerships()
            XCTFail("Expected unsupported version error")
        } catch let error as FileCardOwnershipRepositoryError {
            XCTAssertEqual(
                error,
                .unsupportedVersion(999)
            )
        }
    }
}
