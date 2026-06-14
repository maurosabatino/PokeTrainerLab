// swiftlint:disable file_length
import CoreMotion
import SwiftUI

private enum CardTiltConfiguration {
    static let maxDegrees: Double = 15.0
    static let motionUpdateInterval: Double = 1.0 / 60
    static let motionDeadzone: Double = 0.3
    static let dragMaxWidth: Double = 300
    static let dragMaxHeight: Double = 420
}

struct CardDetailView: View {
    @State private var viewModel: CardDetailViewModel
    @State private var selectedTab: DetailTab = .info
    @State private var isFullscreenPresented = false

    enum DetailTab: String, CaseIterable {
        case info = "Info"
        case variants = "Varianti"
        case decks = "Mazzi"
    }

    init(
        cardID: PokemonCard.ID,
        variants: [PokemonCard] = [],
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        logger: AppLogger? = nil
    ) {
        _viewModel = State(
            initialValue: CardDetailViewModel(
                cardID: cardID,
                variants: variants,
                cardRepository: cardRepository,
                cardOwnershipRepository: cardOwnershipRepository,
                logger: logger
            )
        )
    }

    var body: some View {
        Group {
            if let card = viewModel.card {
                mainLayout(card: card)
            } else if let errorMessage = viewModel.errorMessage {
                ContentUnavailableView(
                    "Non riesco a caricare la carta",
                    systemImage: "wifi.exclamationmark",
                    description: Text(errorMessage)
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ProgressView("Caricamento...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(PTLColors.groupedBackground)
        .navigationTitle(viewModel.card?.name ?? "Carta")
        .navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.load() }
        .sheet(isPresented: $isFullscreenPresented) {
            if let card = viewModel.card {
                CardDetailFullscreenSheet(card: card)
            }
        }
    }

    // MARK: - Main layout

    private func mainLayout(card: PokemonCard) -> some View {
        VStack(spacing: 0) {
            CardDetailHeroView(
                card: card,
                variants: viewModel.variants,
                copiesCount: viewModel.copiesCount(for:),
                variantTitle: viewModel.variantTitle(for:),
                onThumbnailTapped: { isFullscreenPresented = true }
            )
            .background(PTLColors.appBackground)

            Divider()

            Picker("Sezione", selection: $selectedTab) {
                ForEach(DetailTab.allCases, id: \.self) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .padding(.horizontal, PTLSpacing.md)
            .padding(.vertical, PTLSpacing.sm)
            .background(PTLColors.appBackground)

            Divider()

            ScrollView {
                VStack(spacing: PTLSpacing.md) {
                    switch selectedTab {
                    case .info:
                        infoTabContent(card: card)
                    case .variants:
                        variantsContent
                    case .decks:
                        decksPlaceholder
                    }
                }
                .padding(PTLSpacing.md)
            }
            .background(PTLColors.groupedBackground)
            .frame(maxHeight: .infinity)
        }
    }

    // MARK: - Info tab

    @ViewBuilder
    private func infoTabContent(card: PokemonCard) -> some View {
        if let details = card.pokemonDetails {
            statsCard(details: details)
        }
        if !card.rules.isEmpty {
            movesCard(card: card)
        }
    }

    private func statsCard(details: PokemonDetails) -> some View {
        PTLCardContainer {
            VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                Label("Statistiche", systemImage: "chart.bar.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PTLColors.primaryText)

                LazyVGrid(
                    columns: [GridItem(.flexible()), GridItem(.flexible())],
                    spacing: PTLSpacing.sm
                ) {
                    statCell(label: "PS") {
                        Text(details.hp.map(String.init) ?? "—")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(PTLColors.primaryText)
                    }
                    statCell(label: "Tipo") { energyRow(types: details.types) }
                    statCell(label: "Debolezza") { weaknessContent(details.weakness) }
                    statCell(label: "Ritirata") { retreatContent(details.retreatCost) }
                }
            }
        }
    }

    private func statCell(label: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(PTLColors.secondaryText)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PTLSpacing.sm)
        .background(Color(.secondarySystemFill))
        .clipShape(RoundedRectangle(cornerRadius: PTLCornerRadius.sm))
    }

    @ViewBuilder
    private func energyRow(types: [EnergyType]) -> some View {
        if types.isEmpty {
            Text("—")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PTLColors.primaryText)
        } else {
            HStack(spacing: 4) {
                ForEach(types, id: \.self) { EnergyCircle(type: $0, size: 20) }
            }
        }
    }

    @ViewBuilder
    private func weaknessContent(_ weakness: CardWeakness?) -> some View {
        if let weakness {
            HStack(spacing: 4) {
                ForEach(weakness.types, id: \.self) { EnergyCircle(type: $0, size: 20) }
                if let op = weakness.operatorSymbol, let amount = weakness.amount {
                    Text(verbatim: "\(op)\(amount)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(PTLColors.primaryText)
                }
            }
        } else {
            Text("—")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PTLColors.primaryText)
        }
    }

    @ViewBuilder
    private func retreatContent(_ cost: Int?) -> some View {
        if let cost, cost > 0 {
            HStack(spacing: 2) {
                ForEach(0 ..< min(cost, 5), id: \.self) { _ in EnergyCircle(type: .colorless, size: 20) }
            }
        } else {
            Text("—")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PTLColors.primaryText)
        }
    }

    private func movesCard(card: PokemonCard) -> some View {
        PTLCardContainer {
            VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                Label("Testo carta", systemImage: "doc.text.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PTLColors.primaryText)

                VStack(spacing: 0) {
                    ForEach(Array(card.rules.enumerated()), id: \.offset) { index, rule in
                        if index > 0 { Divider() }
                        CardRuleBlockView(rule: rule)
                    }
                }
            }
        }
    }

    // MARK: - Variants tab

    private var variantsContent: some View {
        PTLCardContainer {
            VStack(spacing: 0) {
                ForEach(Array(viewModel.variants.enumerated()), id: \.offset) { index, variant in
                    if index > 0 { Divider().padding(.leading, 68) }
                    variantRow(variant)
                }
            }
        }
    }

    private func variantRow(_ variant: PokemonCard) -> some View {
        HStack(spacing: PTLSpacing.md) {
            CardThumbnailImageView(card: variant)
                .frame(width: 48, height: 67)

            CardOwnershipCounterRow(
                title: viewModel.variantTitle(for: variant),
                copiesCount: viewModel.copiesCount(for: variant),
                isUpdating: viewModel.isUpdatingOwnership,
                onDecrement: { Task { [weak viewModel] in await viewModel?.decrementOwnership(for: variant) } },
                onIncrement: { Task { [weak viewModel] in await viewModel?.incrementOwnership(for: variant) } }
            )
        }
        .padding(.vertical, PTLSpacing.xs)
    }

    // MARK: - Decks tab

    private var decksPlaceholder: some View {
        ContentUnavailableView(
            "Prossimamente",
            systemImage: "rectangle.stack.badge.play",
            description: Text(verbatim: "Vedrai qui i mazzi che contengono questa carta.")
        )
        .padding(.top, PTLSpacing.xl)
    }
}

// MARK: - Fullscreen sheet

private struct CardDetailFullscreenSheet: View {
    let card: PokemonCard

    @State private var tiltX: Double = 0
    @State private var tiltY: Double = 0
    @State private var isEffectActive = false
    @State private var motionManager = CMMotionManager()
    @State private var scale: CGFloat = 1.0
    @GestureState private var pinchScale: CGFloat = 1.0

    private var hasFoilEffect: Bool {
        card.foil != nil && card.images.foil != nil
    }

    var body: some View {
        ZStack {
            Color.black

            if let url = card.images.front {
                CachedAsyncImage(url: url) { phase in
                    if case let .success(img) = phase {
                        img
                            .resizable()
                            .scaledToFill()
                            .blur(radius: 40)
                            .saturation(1.5)
                            .opacity(0.5)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            }

            foilCardStack
                .aspectRatio(63.0 / 88.0, contentMode: .fit)
                .padding(.horizontal, PTLSpacing.lg)
                .rotation3DEffect(.degrees(tiltX), axis: (x: 1, y: 0, z: 0))
                .rotation3DEffect(.degrees(tiltY), axis: (x: 0, y: 1, z: 0))
                .scaleEffect(scale * pinchScale)
                .gesture(magnificationGesture)
                .simultaneousGesture(tiltDragGesture)
        }
        .ignoresSafeArea()
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(.black)
        .onAppear {
            isEffectActive = true
            startMotionTracking()
        }
        .onDisappear { stopMotionTracking() }
    }

    // MARK: - Card stack

    private var foilCardStack: some View {
        ZStack {
            CachedAsyncImage(url: card.images.front) { phase in
                switch phase {
                case let .success(img):
                    img.resizable().scaledToFit()
                default:
                    Color(.secondarySystemFill)
                }
            }

            if hasFoilEffect, isEffectActive {
                foilGradientLayer
                etchLayer
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.4), radius: 24, y: 12)
    }

    // MARK: - Foil layers

    @ViewBuilder
    private var foilGradientLayer: some View {
        if let foilURL = card.images.foil {
            TimelineView(.periodic(from: .now, by: 1.0 / 30)) { context in
                let elapsed = context.date.timeIntervalSinceReferenceDate
                let autoAngle = elapsed.truncatingRemainder(dividingBy: 12) / 12 * 360
                iridescenceGradient(phase: autoAngle + tiltY * 4)
            }
            .mask {
                CachedAsyncImage(url: foilURL) { phase in
                    if case let .success(img) = phase {
                        img.resizable().scaledToFit().luminanceToAlpha()
                    } else {
                        Color.clear
                    }
                }
            }
            .blendMode(.screen)
            .opacity(0.38)
            .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private var etchLayer: some View {
        if let etchURL = card.images.etch {
            CachedAsyncImage(url: etchURL) { phase in
                if case let .success(img) = phase {
                    img.resizable().scaledToFit()
                }
            }
            .blendMode(.overlay)
            .opacity(0.4)
            .allowsHitTesting(false)
        }
    }

    // MARK: - Gradient

    @ViewBuilder
    private func iridescenceGradient(phase: Double) -> some View {
        if #available(iOS 18.0, *) {
            meshGradient(phase: phase)
        } else {
            AngularGradient(
                colors: [
                    Color(hue: 0.58, saturation: 0.50, brightness: 0.95),
                    Color(hue: 0.72, saturation: 0.45, brightness: 0.90),
                    Color(hue: 0.88, saturation: 0.40, brightness: 0.95),
                    Color(hue: 0.08, saturation: 0.50, brightness: 0.90),
                    Color(hue: 0.42, saturation: 0.45, brightness: 0.92),
                    Color(hue: 0.58, saturation: 0.50, brightness: 0.95)
                ],
                center: .center
            )
            .hueRotation(.degrees(phase))
        }
    }

    @available(iOS 18.0, *)
    private func meshGradient(phase: Double) -> some View {
        let hue = phase.truncatingRemainder(dividingBy: 360) / 360
        let normalized = hue < 0 ? hue + 1 : hue
        // 2/3 of the spectrum: skips the yellow-green band for a more pearl/prismatic look
        let hueSpread = 0.65
        return MeshGradient(
            width: 3,
            height: 3,
            points: [
                .init(0, 0), .init(0.5, 0), .init(1, 0),
                .init(0, 0.5), .init(0.5, 0.5), .init(1, 0.5),
                .init(0, 1), .init(0.5, 1), .init(1, 1)
            ],
            colors: (0 ..< 9).map { idx in
                let isFocal = idx == 4
                return Color(
                    hue: (normalized + Double(idx) / 9 * hueSpread).truncatingRemainder(dividingBy: 1),
                    saturation: 0.50,
                    brightness: isFocal ? 0.85 : 0.72
                )
            }
        )
    }

    // MARK: - Motion tracking

    private func startMotionTracking() {
        guard hasFoilEffect else { return }
        #if !targetEnvironment(simulator)
        guard motionManager.isDeviceMotionAvailable else { return }
        motionManager.deviceMotionUpdateInterval = CardTiltConfiguration.motionUpdateInterval
        motionManager.startDeviceMotionUpdates(to: .main) { motion, _ in
            guard let motion else { return }
            let maxDeg = CardTiltConfiguration.maxDegrees
            let newX = max(-maxDeg, min(maxDeg, motion.gravity.y * maxDeg))
            let newY = max(-maxDeg, min(maxDeg, -motion.gravity.x * maxDeg))
            guard abs(newX - tiltX) > CardTiltConfiguration.motionDeadzone
                || abs(newY - tiltY) > CardTiltConfiguration.motionDeadzone else { return }
            tiltX = newX
            tiltY = newY
        }
        #endif
    }

    private func stopMotionTracking() {
        #if !targetEnvironment(simulator)
        motionManager.stopDeviceMotionUpdates()
        #endif
    }

    // MARK: - Pinch zoom

    private var magnificationGesture: some Gesture {
        MagnificationGesture()
            .updating($pinchScale) { value, state, _ in state = value }
            .onEnded { value in scale = min(3.0, max(1.0, scale * value)) }
    }

    // MARK: - Tilt drag

    private var tiltDragGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                let maxDeg = CardTiltConfiguration.maxDegrees
                tiltY = max(-maxDeg, min(maxDeg, Double(value.translation.width) / CardTiltConfiguration.dragMaxWidth * maxDeg))
                tiltX = max(-maxDeg, min(maxDeg, -Double(value.translation.height) / CardTiltConfiguration.dragMaxHeight * maxDeg))
            }
            .onEnded { _ in
                #if targetEnvironment(simulator)
                withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) {
                    tiltX = 0
                    tiltY = 0
                }
                #endif
                // On device CoreMotion resumes naturally on the next update
            }
    }
}

#Preview("Light") {
    NavigationStack {
        CardDetailView(
            cardID: TestPreviewFactory.card().id,
            cardRepository: MockCardRepository(),
            cardOwnershipRepository: InMemoryCardOwnershipRepository()
        )
    }
}

#Preview("Dark") {
    NavigationStack {
        CardDetailView(
            cardID: TestPreviewFactory.card().id,
            cardRepository: MockCardRepository(),
            cardOwnershipRepository: InMemoryCardOwnershipRepository()
        )
    }
    .preferredColorScheme(.dark)
}
