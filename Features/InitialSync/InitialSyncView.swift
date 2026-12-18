import SwiftUI
import PokeTrainerLabDesignSystem

struct InitialSyncView: View {
    @State var viewModel: InitialSyncViewModel
    @State private var animationPhase: Int = 0

    var body: some View {
        ZStack {
            PTLColors.background
                .ignoresSafeArea()

            VStack(spacing: PTLSpacing.xl) {
                Spacer()

                appIcon
                pulsingCircles
                progressSection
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
            .foregroundStyle(PTLColors.binderBlue)
    }

    private var pulsingCircles: some View {
        HStack(spacing: PTLSpacing.sm) {
            ForEach(0 ..< 3) { index in
                PhaseAnimator([false, true], trigger: animationPhase) { isExpanded in
                    Circle()
                        .fill(PTLColors.binderBlue)
                        .frame(width: 14, height: 14)
                        .scaleEffect(isExpanded ? 1.2 : 0.8)
                        .opacity(isExpanded ? 1.0 : 0.4)
                } animation: { _ in
                    .easeInOut(duration: 0.6).delay(Double(index) * 0.2)
                }
            }
        }
        .onAppear { animationPhase += 1 }
    }

    private var progressSection: some View {
        // SyncOrchestrator runs as a single async call without per-set progress
        // signals, so we render an indeterminate bar while it works.
        ProgressView()
            .progressViewStyle(.linear)
            .tint(PTLColors.binderBlue)
            .frame(width: 280)
    }

    private var statusText: some View {
        Text(verbatim: viewModel.isRunning ? "Sincronizzazione in corso..." : "Pronto")
            .font(.subheadline)
            .foregroundStyle(PTLColors.secondaryText)
            .multilineTextAlignment(.center)
    }

    private func errorSection(message: String) -> some View {
        VStack(spacing: PTLSpacing.sm) {
            Text(message)
                .font(.subheadline)
                .foregroundStyle(PTLColors.danger)
                .multilineTextAlignment(.center)

            Button(L10n.InitialSync.retry) {
                Task { [weak viewModel = viewModel] in await viewModel?.retry() }
            }
            .buttonStyle(.borderedProminent)
            .tint(PTLColors.binderBlue)
        }
    }

    private func partialSection(message: String) -> some View {
        VStack(spacing: PTLSpacing.sm) {
            Label(message, systemImage: "exclamationmark.triangle")
                .font(.subheadline)
                .foregroundStyle(PTLColors.warning)
                .multilineTextAlignment(.center)

            Button(L10n.InitialSync.retry) {
                Task { [weak viewModel = viewModel] in await viewModel?.retry() }
            }
            .buttonStyle(.borderedProminent)
            .tint(PTLColors.binderBlue)

            Button(L10n.InitialSync.continueWithPartial) {
                viewModel.continueWithPartialCatalog()
            }
            .buttonStyle(.bordered)
        }
    }
}
