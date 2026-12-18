import SwiftUI
import PokeTrainerLabDesignSystem

struct OfflineDownloadSection: View {
    @Bindable var manager: OfflineDownloadManager

    var body: some View {
        Section {
            if let progress = manager.coordinator.progress {
                VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                    Text(progress.currentSetName).font(.subheadline.weight(.medium))
                    Text(progress.isDownloadingImages ? L10n.Offline.images : L10n.Offline.information)
                        .font(.caption).foregroundStyle(PTLColors.secondaryText)
                    ProgressView(value: progress.fraction)
                    Text(verbatim: "\(progress.completed) / \(progress.total)")
                        .font(.caption.monospacedDigit()).foregroundStyle(PTLColors.secondaryText)
                }
            }
            if manager.isWaitingForSystem || (manager.isRequested && !manager.coordinator.isRunning) {
                Label(L10n.Offline.waiting, systemImage: "clock")
                    .font(.footnote).foregroundStyle(PTLColors.secondaryText)
            }
            if let error = manager.errorMessage {
                Text(error).font(.footnote).foregroundStyle(PTLColors.secondaryText)
            }
            if manager.didComplete {
                Label(L10n.Offline.complete, systemImage: "checkmark.circle")
                    .foregroundStyle(PTLColors.success)
            }
            if manager.isRequested {
                if !manager.coordinator.isRunning, !manager.isWaitingForSystem {
                    Button(L10n.Offline.resume) { Task { await manager.requestOfflineDownload() } }
                }
                Button(L10n.Offline.pause) { manager.pause() }
            } else {
                Button {
                    Task { await manager.requestOfflineDownload() }
                } label: {
                    Label(L10n.Offline.start, systemImage: "arrow.down.circle")
                }
            }
        } header: {
            Text(L10n.Offline.title)
        } footer: {
            if #available(iOS 26.0, *) {
                Text(L10n.Offline.description)
            } else {
                Text(L10n.Offline.legacyDescription)
            }
        }
    }
}
