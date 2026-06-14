import SwiftUI

struct InitialSyncView: View {
    @State var viewModel: InitialSyncViewModel
    @State private var animationPhase: Int = 0

    var body: some View {
        ZStack {
            Color(.systemBackground)
                .ignoresSafeArea()

            VStack(spacing: PTLSpacing.xl) {
                Spacer()

                appIcon
                pulsingCircles
                progressSection
                statusText

                Spacer()

                if !viewModel.failedSets.isEmpty, viewModel.isCompleted {
                    failedSetsBanner
                }

                if viewModel.skippedCards > 0, viewModel.isCompleted {
                    skippedCardsBanner
                }

                if let errorMessage = viewModel.error {
                    errorSection(message: errorMessage)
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
        VStack(spacing: PTLSpacing.sm) {
            ProgressView(value: viewModel.progress?.fraction ?? 0)
                .tint(PTLColors.binderBlue)
                .frame(width: 280)

            if let progress = viewModel.progress {
                Text(verbatim: "\(progress.completedSets)/\(progress.totalSets) set")
                    .font(.caption)
                    .foregroundStyle(PTLColors.secondaryText)
            }
        }
    }

    private var statusText: some View {
        Text(phaseText)
            .font(.subheadline)
            .foregroundStyle(PTLColors.secondaryText)
            .multilineTextAlignment(.center)
            .animation(.default, value: viewModel.progress?.phase.hashValue)
    }

    private var phaseText: String {
        guard let progress = viewModel.progress else {
            return "Preparazione..."
        }
        switch progress.phase {
        case .loadingMetadata:
            return "Caricamento metadati..."
        case .downloadingCards:
            let name = progress.currentSetName.isEmpty ? "" : " (\(progress.currentSetName))"
            return "Scaricamento\(name)..."
        case .finalizing:
            return "Finalizzazione..."
        }
    }

    private var failedSetsBanner: some View {
        HStack(spacing: PTLSpacing.xs) {
            Image(systemName: "exclamationmark.triangle.fill")
            Text(verbatim: "\(viewModel.failedSets.count) set non scaricati, disponibili al prossimo aggiornamento.")
                .font(.caption)
        }
        .foregroundStyle(PTLColors.deepInk)
        .padding(PTLSpacing.sm)
        .background(PTLColors.amber.opacity(0.2))
        .clipShape(RoundedRectangle(cornerRadius: PTLCornerRadius.sm))
    }

    private var skippedCardsBanner: some View {
        HStack(spacing: PTLSpacing.xs) {
            Image(systemName: "exclamationmark.circle.fill")
            Text(verbatim: "\(viewModel.skippedCards) carte saltate per dati non validi.")
                .font(.caption)
        }
        .foregroundStyle(PTLColors.deepInk)
        .padding(PTLSpacing.sm)
        .background(PTLColors.amber.opacity(0.15))
        .clipShape(RoundedRectangle(cornerRadius: PTLCornerRadius.sm))
    }

    private func errorSection(message: String) -> some View {
        VStack(spacing: PTLSpacing.sm) {
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.red)
                .multilineTextAlignment(.center)

            Button("Riprova") {
                Task { [weak viewModel] in await viewModel?.retry() }
            }
            .buttonStyle(.borderedProminent)
            .tint(PTLColors.binderBlue)
        }
    }
}
