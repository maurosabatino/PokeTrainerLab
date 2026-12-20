import SwiftUI
import PokeTrainerLabDesignSystem

/// One legal document shown in Settings (privacy summary, IP disclaimer,
/// credits). Typed data only: title/body come from L10n, so the view stays a
/// plain renderer and the full policy lives in `Docs/release/privacy-policy.md`.
struct LegalDocument: Identifiable {
    let id: String
    let title: String
    let body: String
    let systemImage: String

    static var all: [LegalDocument] {
        [
            LegalDocument(
                id: "privacy",
                title: L10n.Settings.Legal.privacyTitle,
                body: L10n.Settings.Legal.privacyBody,
                systemImage: "hand.raised"
            ),
            LegalDocument(
                id: "disclaimer",
                title: L10n.Settings.Legal.disclaimerTitle,
                body: L10n.Settings.Legal.disclaimerBody,
                systemImage: "info.circle"
            ),
            LegalDocument(
                id: "credits",
                title: L10n.Settings.Legal.creditsTitle,
                body: L10n.Settings.Legal.creditsBody,
                systemImage: "text.book.closed"
            )
        ]
    }
}

/// Settings section with the in-app legal texts and the app version, so the
/// privacy summary and the IP disclaimer are readable without a network
/// connection or an external page.
struct LegalSection: View {
    @Environment(\.appTheme) private var appTheme
    var body: some View {
        Section(L10n.Settings.Legal.sectionTitle) {
            ForEach(LegalDocument.all) { document in
                NavigationLink {
                    LegalDocumentView(document: document)
                } label: {
                    Label(document.title, systemImage: document.systemImage)
                }
            }

            LabeledContent(L10n.Settings.Legal.versionLabel, value: Self.versionText)
                .foregroundStyle(appTheme.palette.textSecondary)
        }
    }

    /// Marketing version and build from the bundle, e.g. "1.0.0 (1)".
    /// Falls back to a dash in previews/tests where the keys are absent.
    static var versionText: String {
        versionText(
            marketingVersion: Bundle.main.object(
                forInfoDictionaryKey: "CFBundleShortVersionString"
            ) as? String,
            build: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        )
    }

    static func versionText(marketingVersion: String?, build: String?) -> String {
        switch (marketingVersion, build) {
        case let (version?, build?):
            "\(version) (\(build))"
        case let (version?, nil):
            version
        default:
            "—"
        }
    }
}

private struct LegalDocumentView: View {
    @Environment(\.appTheme) private var appTheme
    let document: LegalDocument

    var body: some View {
        ScrollView {
            Text(document.body)
                .font(.body)
                .foregroundStyle(appTheme.palette.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
                .padding(PTLSpacing.md)
        }
        .background(appTheme.palette.background)
        .navigationTitle(document.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        List {
            LegalSection()
        }
    }
}
