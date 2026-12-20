import Foundation
import Observation
import PokeTrainerLabDomain
import SwiftUI
import UniformTypeIdentifiers
import PokeTrainerLabDesignSystem

/// Settings state for the user-imported ban list. There is no fetchable
/// ban-list source (see `FormatBanLists`), so this is import/remove only:
/// a document either validates whole and replaces the stored one, or
/// nothing changes and the exact validation error is shown.
@Observable
@MainActor
final class BanListSettingsViewModel {
    private(set) var stored: StoredBanList?
    private(set) var statusMessage: String?
    private(set) var errorMessage: String?

    private let repository: any BanListRepository
    private let parser = ParseBanListDocumentUseCase()
    private let logger: AppLogger?

    init(repository: any BanListRepository, logger: AppLogger? = nil) {
        self.repository = repository
        self.logger = logger
        stored = repository.load()
    }

    func importDocument(from url: URL) {
        statusMessage = nil
        errorMessage = nil
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }
        do {
            if let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
               size > ParseBanListDocumentUseCase.maxFileBytes {
                throw BanListImportError.fileTooLarge(
                    limitBytes: ParseBanListDocumentUseCase.maxFileBytes
                )
            }
            let document = try parser.execute(data: Data(contentsOf: url))
            try repository.save(document, importedAt: Date())
            stored = repository.load()
            statusMessage = L10n.Settings.BanList.importedOK(document.totalEntryCount)
        } catch let error as BanListImportError {
            logger?.warning("Ban list import rejected: \(error)")
            errorMessage = Self.message(for: error)
        } catch {
            logger?.error("Ban list import failed: \(error)")
            errorMessage = L10n.Settings.BanList.readFailed(error.localizedDescription)
        }
    }

    func importFailed(_ error: Error) {
        errorMessage = L10n.Settings.BanList.readFailed(error.localizedDescription)
    }

    func remove() {
        repository.remove()
        stored = nil
        errorMessage = nil
        statusMessage = L10n.Settings.BanList.removedOK
    }

    private static func message(for error: BanListImportError) -> String {
        switch error {
        case .emptyFile:
            return L10n.Settings.BanList.Error.emptyFile
        case .fileTooLarge(let limitBytes):
            return L10n.Settings.BanList.Error.fileTooLarge(limitBytes / 1024)
        case .invalidJSON:
            return L10n.Settings.BanList.Error.invalidJSON
        case .rootNotObject:
            return L10n.Settings.BanList.Error.rootNotObject
        case .unknownField(let field):
            return L10n.Settings.BanList.Error.unknownField(field)
        case .missingField(let field):
            return L10n.Settings.BanList.Error.missingField(field)
        case .invalidFieldType(let field):
            return L10n.Settings.BanList.Error.invalidFieldType(field)
        case .unsupportedSchemaVersion(let version):
            return L10n.Settings.BanList.Error.unsupportedVersion(version)
        case .invalidUpdatedAt(let value):
            return L10n.Settings.BanList.Error.invalidUpdatedAt(value)
        case .emptyBanList:
            return L10n.Settings.BanList.Error.emptyList
        case .tooManyEntries(let limit):
            return L10n.Settings.BanList.Error.tooManyEntries(limit)
        case .invalidEntry(let format, let index, let reason):
            return L10n.Settings.BanList.Error.invalidEntry(
                format: format, index: index + 1, reason: message(for: reason)
            )
        case .duplicateEntry(let format, let index):
            return L10n.Settings.BanList.Error.duplicateEntry(format: format, index: index + 1)
        }
    }

    private static func message(for reason: BanListImportError.EntryReason) -> String {
        switch reason {
        case .notObject:
            return L10n.Settings.BanList.Error.Reason.notObject
        case .unknownField(let field):
            return L10n.Settings.BanList.Error.Reason.unknownField(field)
        case .missingCardName:
            return L10n.Settings.BanList.Error.Reason.missingCardName
        case .emptyCardName:
            return L10n.Settings.BanList.Error.Reason.emptyCardName
        case .cardNameTooLong:
            return L10n.Settings.BanList.Error.Reason.cardNameTooLong
        case .invalidSetAbbreviation:
            return L10n.Settings.BanList.Error.Reason.invalidSetAbbreviation
        case .invalidDeckLimitID:
            return L10n.Settings.BanList.Error.Reason.invalidDeckLimitID
        }
    }
}

struct BanListSection: View {
    @Environment(\.appTheme) private var appTheme
    @State private var viewModel: BanListSettingsViewModel
    @State private var showImportPicker = false
    @State private var showRemoveConfirmation = false

    init(repository: any BanListRepository, logger: AppLogger? = nil) {
        _viewModel = State(
            initialValue: BanListSettingsViewModel(repository: repository, logger: logger)
        )
    }

    var body: some View {
        Section {
            statusRows
            Button {
                showImportPicker = true
            } label: {
                Label(
                    viewModel.stored == nil
                        ? L10n.Settings.BanList.importButton
                        : L10n.Settings.BanList.replaceButton,
                    systemImage: "square.and.arrow.down"
                )
            }
            if viewModel.stored != nil {
                Button(role: .destructive) {
                    showRemoveConfirmation = true
                } label: {
                    Label(L10n.Settings.BanList.removeButton, systemImage: "trash")
                }
            }
            if let status = viewModel.statusMessage {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
            if let error = viewModel.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.warning)
            }
        } header: {
            Text(L10n.Settings.BanList.sectionTitle)
        } footer: {
            Text(L10n.Settings.BanList.footer)
        }
        .fileImporter(
            isPresented: $showImportPicker,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first {
                    viewModel.importDocument(from: url)
                }
            case .failure(let error):
                viewModel.importFailed(error)
            }
        }
        .confirmationDialog(
            L10n.Settings.BanList.removeConfirmTitle,
            isPresented: $showRemoveConfirmation,
            titleVisibility: .visible
        ) {
            Button(L10n.Settings.BanList.removeButton, role: .destructive) {
                viewModel.remove()
            }
        } message: {
            Text(L10n.Settings.BanList.removeConfirmMessage)
        }
    }

    @ViewBuilder
    private var statusRows: some View {
        if let stored = viewModel.stored {
            LabeledContent(
                L10n.Settings.BanList.statusLabel,
                value: L10n.Settings.BanList.statusImported(
                    standard: stored.document.standard.count,
                    expanded: stored.document.expanded.count
                )
            )
            .font(.caption)
            .foregroundStyle(appTheme.palette.textSecondary)
            if let source = stored.document.source {
                LabeledContent(L10n.Settings.BanList.sourceLabel, value: source)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
            if let updatedAt = stored.document.updatedAt {
                LabeledContent(L10n.Settings.BanList.updatedLabel, value: updatedAt)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
            LabeledContent(
                L10n.Settings.BanList.importedLabel,
                value: stored.importedAt.formatted(date: .abbreviated, time: .shortened)
            )
            .font(.caption)
            .foregroundStyle(appTheme.palette.textSecondary)
        } else {
            Text(L10n.Settings.BanList.statusNone)
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
        }
    }
}
