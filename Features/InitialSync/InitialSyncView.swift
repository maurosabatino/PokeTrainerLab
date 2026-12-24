import SwiftUI
import PokeTrainerLabDesignSystem

struct InitialSyncView: View {
    @Environment(\.appTheme) private var appTheme
    @State var viewModel: InitialSyncViewModel

    var body: some View {
        ZStack {
            appTheme.palette.background
                .ignoresSafeArea()

            VStack(spacing: PTLSpacing.xl) {
                Spacer()

                appIcon
                skeletonSection
                statusText

                Spacer()

                if let errorMessage = viewModel.error {
                    errorSection(message: errorMessage)
                } else if let partialWarning = viewModel.partialWarning {
                    partialSection(message: partialWarning)
                }
            }
            .padding(.horizontal, PTLSpacing.xl)
            .padding(.bottom, PTLSpacing.xl)
        }
        .task { await viewModel.startSync() }
    }

    // MARK: - Subviews

    private var appIcon: some View {
        Image(systemName: "tray.2.fill")
            .font(.system(size: 56))
            .foregroundStyle(appTheme.palette.accent)
    }

    /// Sync has no per-set progress signal, so loading is a shimmer
    /// skeleton (static under Reduce Motion), never a spinner or an
    /// indeterminate bar. A determinate fraction would stay a bar.
    private var skeletonSection: some View {
        VStack(spacing: PTLSpacing.sm) {
            ForEach(0 ..< 3, id: \.self) { _ in
                PTLSkeletonCard()
            }
        }
        .frame(maxWidth: 480)
        .accessibilityHidden(true)
    }

    private var statusText: some View {
        Text(verbatim: viewModel.isRunning ? "Sincronizzazione in corso..." : "Pronto")
            .font(.subheadline)
            .foregroundStyle(appTheme.palette.textSecondary)
            .multilineTextAlignment(.center)
    }

    private func errorSection(message: String) -> some View {
        VStack(spacing: PTLSpacing.sm) {
            Text(message)
                .font(.subheadline)
                .foregroundStyle(appTheme.palette.danger)
                .multilineTextAlignment(.center)

            Button(L10n.InitialSync.retry) {
                Task { [weak viewModel = viewModel] in await viewModel?.retry() }
            }
            .buttonStyle(.borderedProminent)
            .tint(appTheme.palette.accent)
            if viewModel.hasLocalCatalog {
                Button(L10n.InitialSync.continueWithPartial) {
                    viewModel.continueWithPartialCatalog()
                }
                .buttonStyle(.bordered)
                .disabled(viewModel.isRunning)
            }
        }
    }

    private func partialSection(message: String) -> some View {
        VStack(spacing: PTLSpacing.sm) {
            Label(message, systemImage: "exclamationmark.triangle")
                .font(.subheadline)
                .foregroundStyle(appTheme.palette.warning)
                .multilineTextAlignment(.center)

            Button(L10n.InitialSync.retry) {
                Task { [weak viewModel = viewModel] in await viewModel?.retry() }
            }
            .buttonStyle(.borderedProminent)
            .tint(appTheme.palette.accent)

            Button(L10n.InitialSync.continueWithPartial) {
                viewModel.continueWithPartialCatalog()
            }
            .buttonStyle(.bordered)
        }
    }
}
