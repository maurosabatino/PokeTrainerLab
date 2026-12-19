import SwiftUI
import PokeTrainerLabDesignSystem

/// Offline payload is card data + set logos/symbols by default. Card
/// artwork loads on demand / for the open set / for per-set opt-ins, so
/// this section also owns the image-cache occupancy and clearing.
struct OfflineDownloadSection: View {
    @Bindable var manager: OfflineDownloadManager
    @State private var showClearConfirmation = false
    @State private var clearErrorMessage: String?

    var body: some View {
        Section {
            if let progress = manager.coordinator.progress {
                VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                    Text(progress.currentSetName).font(.subheadline.weight(.medium))
                    Text(phaseLabel(progress.phase))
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
            Text(L10n.Offline.cardImagesNote)
                .font(.footnote).foregroundStyle(PTLColors.secondaryText)
            Text(L10n.Offline.optedInSets(manager.optedInImageSetCount))
                .font(.footnote).foregroundStyle(PTLColors.secondaryText)
            cacheRows
        } header: {
            Text(L10n.Offline.title)
        } footer: {
            if #available(iOS 26.0, *) {
                Text(L10n.Offline.description)
            } else {
                Text(L10n.Offline.legacyDescription)
            }
        }
        .task { await manager.refreshCacheStats() }
        .confirmationDialog(
            L10n.Settings.Debug.clearImageCacheDialogTitle,
            isPresented: $showClearConfirmation,
            titleVisibility: .visible
        ) {
            Button(L10n.Settings.Debug.clearImageCacheDialogButton, role: .destructive) {
                Task {
                    do {
                        try await manager.clearImageCache()
                    } catch {
                        clearErrorMessage = L10n.Settings.Debug.clearImageCacheError(error.localizedDescription)
                    }
                }
            }
        } message: {
            Text(L10n.Settings.Debug.clearImageCacheDialogMessage)
        }
        .alert(L10n.Common.errorTitle, isPresented: clearErrorBinding) {
            Button(L10n.Common.ok) { clearErrorMessage = nil }
        } message: {
            Text(clearErrorMessage ?? "")
        }
    }

    @ViewBuilder
    private var cacheRows: some View {
        if let stats = manager.cacheStats {
            LabeledContent(
                L10n.Settings.Debug.imageCacheSizeLabel,
                value: ByteCountFormatter.string(fromByteCount: stats.totalBytes, countStyle: .file)
            )
            .foregroundStyle(PTLColors.secondaryText)
            LabeledContent(
                L10n.Offline.cacheBranding,
                value: ByteCountFormatter.string(fromByteCount: stats.brandingBytes, countStyle: .file)
            )
            .font(.footnote)
            .foregroundStyle(PTLColors.secondaryText)
            LabeledContent(
                L10n.Offline.cacheCardImages,
                value: ByteCountFormatter.string(fromByteCount: stats.cardImageBytes, countStyle: .file)
            )
            .font(.footnote)
            .foregroundStyle(PTLColors.secondaryText)
            LabeledContent(L10n.Settings.Debug.imageCacheLabel, value: "\(stats.fileCount)")
                .font(.footnote)
                .foregroundStyle(PTLColors.secondaryText)
            Button(L10n.Settings.Debug.clearImageCacheButton, role: .destructive) {
                showClearConfirmation = true
            }
        }
    }

    private var clearErrorBinding: Binding<Bool> {
        Binding(
            get: { clearErrorMessage != nil },
            set: {
                if !$0 {
                    clearErrorMessage = nil
                }
            }
        )
    }

    private func phaseLabel(_ phase: BackgroundCardSyncCoordinator.Progress.Phase) -> String {
        switch phase {
        case .cardData: L10n.Offline.information
        case .setBranding: L10n.Offline.branding
        case .cardImages: L10n.Offline.images
        }
    }
}
