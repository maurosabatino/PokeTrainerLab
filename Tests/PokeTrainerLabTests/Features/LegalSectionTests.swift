import Foundation
import XCTest
@testable import PokeTrainerLab

/// Release-readiness legal section: version formatting and the document
/// inventory shown in Settings (privacy, IP disclaimer, credits).
final class LegalSectionTests: XCTestCase {
    func test_versionTextCombinesMarketingVersionAndBuild() {
        XCTAssertEqual(
            LegalSection.versionText(marketingVersion: "1.0.0", build: "1"),
            "1.0.0 (1)"
        )
    }

    func test_versionTextFallsBackWithoutBuild() {
        XCTAssertEqual(
            LegalSection.versionText(marketingVersion: "1.0.0", build: nil),
            "1.0.0"
        )
    }

    func test_versionTextFallsBackWithoutVersion() {
        XCTAssertEqual(LegalSection.versionText(marketingVersion: nil, build: "1"), "—")
        XCTAssertEqual(LegalSection.versionText(marketingVersion: nil, build: nil), "—")
    }

    func test_legalDocumentsCoverPrivacyDisclaimerAndCredits() {
        XCTAssertEqual(LegalDocument.all.map(\.id), ["privacy", "disclaimer", "credits"])
        for document in LegalDocument.all {
            XCTAssertFalse(document.title.isEmpty)
            XCTAssertFalse(document.body.isEmpty)
            XCTAssertFalse(document.systemImage.isEmpty)
        }
    }
}
