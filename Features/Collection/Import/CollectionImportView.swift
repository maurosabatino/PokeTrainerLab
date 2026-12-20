import PokeTrainerLabDomain
import SwiftUI
import UniformTypeIdentifiers
import PokeTrainerLabDesignSystem

struct CollectionImportView: View {
    @Environment(\.appTheme) private var appTheme
    @State private var viewModel: CollectionImportViewModel
    @State private var showFilePicker = false
    @State private var selectedURL: URL?
    private let onImported: () -> Void
    private let languages = ["it-IT", "en-US", "fr-FR", "de-DE", "es-ES", "pt-BR", "ja-JP"].map(CardLanguage.init(identifier:))

    init(
        repository: CollectionImportRepository,
        fileLoader: any CollectionImportFileLoading,
        language: CardLanguage,
        logger: AppLogger? = nil,
        onImported: @escaping () -> Void = {}
    ) {
        _viewModel = State(initialValue: CollectionImportViewModel(
            repository: repository, fileLoader: fileLoader, language: language, logger: logger
        ))
        self.onImported = onImported
    }

    var body: some View {
        List {
            Section {
                Text(L10n.CollectionImport.description)
                    .foregroundStyle(appTheme.palette.textSecondary)
                Picker(L10n.CollectionImport.language, selection: Bindable(viewModel).language) {
                    ForEach(languages, id: \.identifier) { language in
                        Text(language.displayName).tag(language)
                    }
                }
                .disabled(viewModel.isWorking || viewModel.didImport)
                Button {
                    selectedURL = nil
                    showFilePicker = true
                } label: {
                    Label(L10n.CollectionImport.chooseFile, systemImage: "doc.badge.plus")
                }
                .disabled(viewModel.isWorking)
                if let filename = viewModel.filename {
                    Text(verbatim: filename).font(.caption).foregroundStyle(appTheme.palette.textSecondary)
                }
            } footer: {
                Text(L10n.CollectionImport.mergeExplanation)
            }
            if viewModel.isWorking {
                Section { ProgressView(L10n.CollectionImport.working) }
            }
            if let error = viewModel.errorMessage {
                Section { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(appTheme.palette.warning) }
            }
            if let plan = viewModel.plan {
                preview(plan)
            }
        }
        .navigationTitle(L10n.CollectionImport.title)
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(
            isPresented: $showFilePicker,
            allowedContentTypes: [.commaSeparatedText, .text],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case let .success(urls): selectedURL = urls.first
            case let .failure(error): viewModel.fileSelectionFailed(error)
            }
        }
        .task(id: ImportRequest(url: selectedURL, language: viewModel.language)) {
            if let selectedURL {
                await viewModel.prepare(url: selectedURL)
            }
        }
    }

    private struct ImportRequest: Hashable {
        let url: URL?
        let language: CardLanguage
    }

    private func preview(_ plan: CollectionImportPlan) -> some View {
        let counts = plan.ownerships.dictionaryByVariantID()
        return Group {
            Section(L10n.CollectionImport.preview) {
                LabeledContent(L10n.CollectionImport.printings, value: plan.ownerships.count.formatted())
                LabeledContent(L10n.CollectionImport.copies, value: plan.copiesCount.formatted())
                LabeledContent(L10n.CollectionImport.totalRows, value: plan.totalRows.formatted())
                LabeledContent(L10n.CollectionImport.zeroQuantity, value: plan.zeroQuantityRows.formatted())
                LabeledContent(
                    L10n.CollectionImport.nonCollection, value: plan.nonCollectionRows.formatted()
                )
                LabeledContent(L10n.CollectionImport.ledgerEntries, value: plan.ledgerEntries.count.formatted())
                LabeledContent(
                    L10n.CollectionImport.syntheticVariants,
                    value: plan.syntheticVariantIDs.count.formatted()
                )
                LabeledContent(L10n.CollectionImport.unresolved, value: plan.issues.count.formatted())
                if viewModel.didImport {
                    Label(L10n.CollectionImport.success, systemImage: "checkmark.circle.fill")
                        .foregroundStyle(appTheme.palette.success)
                } else {
                    Button(L10n.CollectionImport.confirm) {
                        Task {
                            await viewModel.importCollection()
                            if viewModel.didImport {
                                onImported()
                            }
                        }
                    }
                    .disabled(viewModel.isWorking || plan.ownerships.isEmpty)
                }
            }
            if !plan.cards.isEmpty {
                Section {
                    ForEach(Array(plan.cards.prefix(100))) { card in
                        HStack {
                            VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                                Text(card.name)
                                Text(
                                    verbatim: [
                                        card.setCode, card.collectorNumber.full,
                                        card.foil?.type ?? "Normal", card.language.identifier
                                    ].joined(separator: " · ")
                                )
                                .font(.caption)
                                .foregroundStyle(appTheme.palette.textSecondary)
                            }
                            Spacer()
                            Text(counts[card.id]?.copiesCount ?? 0, format: .number)
                                .monospacedDigit()
                        }
                    }
                } header: {
                    Text(verbatim: "\(L10n.CollectionImport.printings) · \(plan.cards.count.formatted())")
                }
            }
            if !plan.issues.isEmpty {
                Section {
                    ForEach(Array(plan.issues.prefix(50))) { issue in
                        VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                            Text(verbatim: "\(issue.line) · \(issue.name)")
                            Text(reason(issue.reason)).font(.caption).foregroundStyle(appTheme.palette.textSecondary)
                            if !issue.detail.isEmpty {
                                Text(verbatim: issue.detail).font(.caption2)
                                    .foregroundStyle(appTheme.palette.textSecondary)
                            }
                        }
                    }
                } header: { Text(L10n.CollectionImport.unresolved) }
                    footer: { Text(L10n.CollectionImport.unresolvedExplanation) }
            }
        }
    }

    private func reason(_ reason: CollectionImportIssue.Reason) -> String {
        switch reason {
        case .invalidRow: L10n.CollectionImport.invalidRow
        case .unsupportedLanguage: L10n.CollectionImport.unsupportedLanguage
        case .cardNotFound: L10n.CollectionImport.cardNotFound
        case .variantNotFound: L10n.CollectionImport.variantNotFound
        }
    }
}

#Preview {
    NavigationStack {
        CollectionImportView(
            repository: PreviewCollectionImporter(), fileLoader: PreviewCollectionFileLoader(),
            language: .appDefault
        )
    }
}

private struct PreviewCollectionImporter: CollectionImportRepository {
    func prepare(_ parsed: ParsedCollectionImport, internationalLanguage _: CardLanguage) async throws -> CollectionImportPlan {
        CollectionImportPlan(cards: [], ownerships: [], issues: [], skippedRows: parsed.skippedRows)
    }

    func apply(_: CollectionImportPlan) async throws {}
}

private struct PreviewCollectionFileLoader: CollectionImportFileLoading {
    func load(_: URL) throws -> ParsedCollectionImport {
        ParsedCollectionImport(rows: [], issues: [], skippedRows: 0)
    }
}
