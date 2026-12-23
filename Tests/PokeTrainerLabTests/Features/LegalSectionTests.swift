import Foundation
import Testing
@testable import PokeTrainerLab

/// Release-readiness legal section: version formatting and the document
/// inventory shown in Settings (privacy, IP disclaimer, credits).
@Suite(.serialized)
final class LegalSectionTests {
    @Test
    func test_versionTextCombinesMarketingVersionAndBuild() {
        #expect((LegalSection.versionText(marketingVersion: "1.0.0", build: "1")) == "1.0.0 (1)")
    }

    @Test
    func test_versionTextFallsBackWithoutBuild() {
        #expect((LegalSection.versionText(marketingVersion: "1.0.0", build: nil)) == "1.0.0")
    }

    @Test
    func test_versionTextFallsBackWithoutVersion() {
        #expect((LegalSection.versionText(marketingVersion: nil, build: "1")) == "—")
        #expect((LegalSection.versionText(marketingVersion: nil, build: nil)) == "—")
    }

    @Test
    func test_legalDocumentsCoverPrivacyDisclaimerAndCredits() {
        #expect((LegalDocument.all.map(\.id)) == ["privacy", "disclaimer", "credits"])
        for document in LegalDocument.all {
            #expect(!(document.title.isEmpty))
            #expect(!(document.body.isEmpty))
            #expect(!(document.systemImage.isEmpty))
        }
    }
}
