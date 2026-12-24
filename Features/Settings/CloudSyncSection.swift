import Observation
import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

@Observable
@MainActor
final class CloudSyncViewModel {
    private(set) var status: UserDataSyncStatus = .off

    private let engine: any UserDataSyncEngine

    init(engine: any UserDataSyncEngine) {
        self.engine = engine
    }

    var isEnabled: Bool {
        switch status {
        case .idle, .syncing, .failed:
            return true
        case .off, .unavailable:
            return false
        }
    }

    var isSyncing: Bool { status == .syncing }

    func refresh() async {
        status = await engine.status()
    }

    func setEnabled(_ enabled: Bool) async {
        status = await engine.setEnabled(enabled)
    }

    func syncNow() async {
        status = await engine.syncNow()
    }
}

struct CloudSyncSection: View {
    @Environment(\.appTheme) private var appTheme
    @State private var viewModel: CloudSyncViewModel

    init(engine: any UserDataSyncEngine) {
        _viewModel = State(initialValue: CloudSyncViewModel(engine: engine))
    }

    var body: some View {
        Section {
            Toggle(
                L10n.Settings.CloudSync.toggle,
                isOn: Binding(
                    get: { viewModel.isEnabled },
                    set: { enabled in
                        Task { [weak viewModel = viewModel] in
                            await viewModel?.setEnabled(enabled)
                        }
                    }
                )
            )
            .accessibilityIdentifier("settings.icloudSync")
            .disabled(viewModel.isSyncing)

            statusRow

            if viewModel.isEnabled {
                Button(L10n.Settings.CloudSync.syncNow) {
                    Task { [weak viewModel = viewModel] in
                        await viewModel?.syncNow()
                    }
                }
                .disabled(viewModel.isSyncing)
            }
        } header: {
            Text(L10n.Settings.CloudSync.sectionTitle)
        } footer: {
            Text(L10n.Settings.CloudSync.footer)
        }
        .task {
            await viewModel.refresh()
            // Opt-in already given: opening Settings is a sync opportunity.
            // There is no background/push sync yet (see iCloud Sync doc).
            if viewModel.isEnabled {
                await viewModel.syncNow()
            }
        }
    }

    @ViewBuilder
    private var statusRow: some View {
        switch viewModel.status {
        case .off:
            statusText(L10n.Settings.CloudSync.statusOff)
        case .unavailable(let reason):
            Label(unavailableText(reason), systemImage: "exclamationmark.triangle")
                .font(.caption)
                .foregroundStyle(appTheme.palette.warning)
        case .idle(let lastSyncAt):
            if let lastSyncAt {
                statusText(L10n.Settings.CloudSync.statusLastSync(
                    lastSyncAt.formatted(date: .abbreviated, time: .shortened)
                ))
            } else {
                statusText(L10n.Settings.CloudSync.statusNeverSynced)
            }
        case .syncing:
            HStack(spacing: PTLSpacing.xs) {
                ProgressView()
                Text(L10n.Settings.CloudSync.statusSyncing)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
        case .failed(let message):
            Label(L10n.Settings.CloudSync.statusFailed(message), systemImage: "exclamationmark.triangle")
                .font(.caption)
                .foregroundStyle(appTheme.palette.warning)
        }
    }

    private func statusText(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(appTheme.palette.textSecondary)
    }

    private func unavailableText(_ reason: UserDataSyncUnavailableReason) -> String {
        switch reason {
        case .noAccount:
            return L10n.Settings.CloudSync.unavailableNoAccount
        case .restricted:
            return L10n.Settings.CloudSync.unavailableRestricted
        case .containerUnavailable:
            return L10n.Settings.CloudSync.unavailableContainer
        case .accountUnknown:
            return L10n.Settings.CloudSync.unavailableUnknown
        }
    }
}
