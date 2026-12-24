import SwiftUI
import UniformTypeIdentifiers
import PokeTrainerLabDesignSystem

struct BackupSection: View {
    @Environment(\.appTheme) private var appTheme
    @Bindable var viewModel: BackupExportViewModel
    @State private var showRestorePicker = false

    var body: some View {
        Section {
            Button {
                Task { await viewModel.prepareCollectionExport() }
            } label: {
                Label(L10n.Settings.Backup.exportCollection, systemImage: "square.and.arrow.up")
            }
            if let url = viewModel.collectionExportURL {
                ShareLink(item: url) {
                    Label(L10n.Settings.Backup.shareCollection, systemImage: "doc.text")
                }
            }
            Button {
                Task { await viewModel.prepareBackupExport() }
            } label: {
                Label(L10n.Settings.Backup.exportBackup, systemImage: "externaldrive.badge.timemachine")
            }
            if let url = viewModel.backupExportURL {
                ShareLink(item: url) {
                    Label(L10n.Settings.Backup.shareBackup, systemImage: "doc.badge.gearshape")
                }
            }
            Button {
                showRestorePicker = true
            } label: {
                Label(L10n.Settings.Backup.restore, systemImage: "arrow.counterclockwise")
            }
            if viewModel.isWorking {
                ProgressView()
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
            Text(L10n.Settings.Backup.sectionTitle)
        } footer: {
            Text(L10n.Settings.Backup.footer)
        }
        .disabled(viewModel.isWorking)
        .fileImporter(
            isPresented: $showRestorePicker,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case let .success(urls):
                if let url = urls.first {
                    Task { await viewModel.restoreBackup(from: url) }
                }
            case let .failure(error):
                viewModel.restoreFailed(error)
            }
        }
    }
}
