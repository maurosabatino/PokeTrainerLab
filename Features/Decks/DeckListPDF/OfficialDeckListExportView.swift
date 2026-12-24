import PDFKit
import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// Official Play! Pokémon deck list export sheet, opened from Deck
/// Detail's export menu. Missing profile data and deck problems (total
/// different from 60, unresolved cards, missing regulation marks) are
/// declared before sharing, and the identity fields can be filled in
/// right here and saved back to the profile. The PDF preview and the
/// shared file are regenerated from the same document whenever a field
/// changes, so what is previewed is what is shared/printed.
struct OfficialDeckListExportView: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.dismiss) private var dismiss
    @State private var draft: PlayIdentityDraft
    @State private var format: OfficialDeckListFormat
    @State private var pdfURL: URL?
    @State private var exportFailed = false
    @State private var savedToProfile = false

    private let deck: Deck
    private let cardsByVariantID: [String: PokemonCard]
    private let userProfileRepository: (any UserProfileRepository)?
    private let baseProfile: UserProfile
    private let logger: AppLogger?

    init(
        deck: Deck,
        cardsByVariantID: [String: PokemonCard],
        userProfileRepository: (any UserProfileRepository)?,
        logger: AppLogger? = nil
    ) {
        self.deck = deck
        self.cardsByVariantID = cardsByVariantID
        self.userProfileRepository = userProfileRepository
        self.logger = logger
        let profile = userProfileRepository?.load() ?? .default
        baseProfile = profile
        _draft = State(initialValue: PlayIdentityDraft(profile: profile))
        _format = State(initialValue: .default(profile: profile))
    }

    var body: some View {
        NavigationStack {
            Form {
                formatSection
                identitySection
                warningsSection
                shareSection
                previewSection
            }
            .navigationTitle(L10n.Decks.PDFExport.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.Common.done) { dismiss() }
                }
            }
            .task(id: regenerationKey) { regeneratePDF() }
            .onChange(of: draft) { _, _ in savedToProfile = false }
        }
    }

    // MARK: - Sections

    private var formatSection: some View {
        Section(L10n.Decks.PDFExport.format) {
            Picker(L10n.Decks.PDFExport.format, selection: $format) {
                ForEach(OfficialDeckListFormat.allCases, id: \.self) { format in
                    Text(format.displayName).tag(format)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
    }

    private var identitySection: some View {
        Section(L10n.Settings.Profile.playSectionTitle) {
            PlayIdentityFields(
                firstName: $draft.firstName,
                lastName: $draft.lastName,
                playerID: $draft.playerID,
                hasDateOfBirth: $draft.hasDateOfBirth,
                dateOfBirth: $draft.dateOfBirth,
                ageDivisionOverride: $draft.ageDivisionOverride
            )
            if userProfileRepository != nil {
                Button {
                    saveToProfile()
                } label: {
                    Label(
                        savedToProfile
                            ? L10n.Decks.PDFExport.savedToProfile
                            : L10n.Decks.PDFExport.saveToProfile,
                        systemImage: savedToProfile ? "checkmark.circle.fill" : "person.crop.circle"
                    )
                }
                .disabled(savedToProfile)
            }
        }
    }

    @ViewBuilder
    private var warningsSection: some View {
        let document = self.document
        if document.hasWarnings {
            Section(L10n.Decks.PDFExport.missingTitle) {
                ForEach(document.missingFields, id: \.self) { field in
                    warningLabel(missingFieldText(field))
                }
                if document.hasTotalWarning {
                    warningLabel(L10n.Decks.PDFExport.totalWarning(document.totalCards))
                }
                if !document.unresolvedRows.isEmpty {
                    warningLabel(
                        L10n.Decks.PDFExport.unresolvedWarning(document.unresolvedTotal)
                    )
                    ForEach(document.unresolvedRows, id: \.self) { row in
                        Text(verbatim: "\(row.quantity) × \(row.label)")
                            .font(.caption)
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                }
                if document.missingRegulationMarkCount > 0 {
                    warningLabel(
                        L10n.Decks.PDFExport.missingRegulationMarkWarning(
                            document.missingRegulationMarkCount
                        )
                    )
                }
            }
        }
    }

    private var shareSection: some View {
        Section {
            if let pdfURL {
                ShareLink(item: pdfURL) {
                    Label(L10n.Decks.PDFExport.sharePDF, systemImage: "square.and.arrow.up")
                }
                .accessibilityIdentifier("deckListPDF.share")
            } else if exportFailed {
                Label(L10n.Common.errorTitle, systemImage: "exclamationmark.triangle")
                Button(L10n.Common.retry) { regeneratePDF() }
            } else {
                ProgressView()
            }
        }
    }

    @ViewBuilder
    private var previewSection: some View {
        if let pdfURL {
            Section(L10n.Decks.PDFExport.preview) {
                OfficialDeckListPDFPreview(url: pdfURL)
                    .frame(height: 420)
                    .accessibilityLabel(L10n.Decks.PDFExport.preview)
            }
        }
    }

    private func warningLabel(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(.subheadline)
            .foregroundStyle(appTheme.palette.warning)
    }

    private func missingFieldText(_ field: OfficialDeckListMissingField) -> String {
        switch field {
        case .playerName: L10n.Decks.PDFExport.missingPlayerName
        case .playerID: L10n.Decks.PDFExport.missingPlayerID
        case .dateOfBirth: L10n.Decks.PDFExport.missingDateOfBirth
        case .ageDivision: L10n.Decks.PDFExport.missingAgeDivision
        }
    }

    // MARK: - Document and PDF

    private var document: OfficialDeckListDocument {
        BuildOfficialDeckListUseCase().execute(
            BuildOfficialDeckListUseCase.Input(
                deck: deck,
                cardsByVariantID: cardsByVariantID,
                profile: draft.applied(to: baseProfile),
                format: format
            )
        )
    }

    private var regenerationKey: RegenerationKey {
        RegenerationKey(draft: draft, format: format, deckID: deck.id)
    }

    private struct RegenerationKey: Hashable {
        let draft: PlayIdentityDraft
        let format: OfficialDeckListFormat
        let deckID: UUID
    }

    private func regeneratePDF() {
        let document = self.document
        var warningLines: [String] = []
        if document.hasTotalWarning {
            warningLines.append(L10n.Decks.PDFExport.footnoteTotal)
        }
        if !document.unresolvedRows.isEmpty {
            warningLines.append(L10n.Decks.PDFExport.footnoteUnresolved)
        }
        do {
            pdfURL = try OfficialDeckListPDFRenderer().writeTemporaryFile(
                OfficialDeckListPDFRenderer.Input(
                    document: document, warningLines: warningLines
                )
            )
            exportFailed = false
        } catch {
            logger?.error("Could not render deck list PDF: \(error)")
            pdfURL = nil
            exportFailed = true
        }
    }

    private func saveToProfile() {
        guard let userProfileRepository else { return }
        userProfileRepository.save(draft.applied(to: baseProfile))
        savedToProfile = true
    }
}

/// Native PDFKit preview of the generated A4 page(s).
private struct OfficialDeckListPDFPreview: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.backgroundColor = .clear
        view.document = PDFDocument(url: url)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        if view.document?.documentURL != url {
            view.document = PDFDocument(url: url)
        }
    }
}
