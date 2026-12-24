import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

extension CardDetailView {
    struct CardComparisonRequest: Identifiable {
        let printing: PokemonCard
        var id: String { printing.identity.variantID }
    }

    enum CardLensSection: String, CaseIterable, Identifiable {
        case collection, play, market

        var id: String { rawValue }

        var title: String {
            switch self {
            case .collection: L10n.CardDetail.collection
            case .play: L10n.CardDetail.lensPlay
            case .market: L10n.CardDetail.lensMarket
            }
        }
    }

    // MARK: - Lente

    func mainLayout(card: PokemonCard) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PTLSpacing.lg) {
                lensArtwork(card: card)
                if browsePager.entries.count > 1, let browseIndex {
                    HStack {
                        Button { browse(-1) } label: {
                            Image(systemName: "chevron.left")
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                            .disabled(!canBrowse(-1))
                            .accessibilityLabel(L10n.CardDetail.previousCard)
                            .accessibilityIdentifier("cardLens.previousCard")
                        Spacer()
                        Text(verbatim: "\(browseIndex + 1) / \(browsePager.entries.count)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(appTheme.palette.textSecondary)
                            .accessibilityIdentifier("cardLens.pageCounter")
                        Spacer()
                        Button { browse(1) } label: {
                            Image(systemName: "chevron.right")
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                            .disabled(!canBrowse(1))
                            .accessibilityLabel(L10n.CardDetail.nextCard)
                            .accessibilityIdentifier("cardLens.nextCard")
                    }
                    .buttonStyle(.plain)
                }
                lensIdentity(card: card)
                if viewModel.printingGroups.count > 1 { reprintRail(card: card) }
                if viewModel.variants.count > 1 { variantRail(card: card) }
                ownershipError
            }
            .padding(.horizontal, PTLSpacing.md)
            .padding(.vertical, PTLSpacing.sm)
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("cardLens.viewer")
        .tint(appTheme.palette.accent)
        .refreshable { await loadPrices(forceCardTraderRefresh: true) }
    }

    private func lensArtwork(card: PokemonCard) -> some View {
        CardThumbnailImageView(card: card, bucket: .detail)
            .frame(maxWidth: 244)
            .aspectRatio(5.0 / 7.0, contentMode: .fit)
            .ptlShadow(.card)
            .padding(.horizontal, PTLSpacing.lg)
            .padding(.vertical, PTLSpacing.xs)
            .frame(maxWidth: .infinity)
            .background {
                CardArtworkBackdrop(candidates: card.images.frontCandidates, presentation: .detail)
                    .padding(.horizontal, -PTLSpacing.md)
            }
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .background(appTheme.palette.surface, in: Circle())
                    .foregroundStyle(appTheme.palette.accentText)
                    .padding(PTLSpacing.xs)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
            // One recognizer selects tap OR swipe. A native Button combined
            // with a simultaneous drag can activate fullscreen after paging.
            .simultaneousGesture(
                DragGesture(minimumDistance: 24)
                    .exclusively(before: TapGesture())
                    .onEnded { value in
                        switch value {
                        case .first(let drag):
                            let translation = drag.translation
                            guard abs(translation.width) >= 48,
                                  abs(translation.width) > abs(translation.height) * 1.5 else { return }
                            browse(translation.width < 0 ? 1 : -1)
                        case .second:
                            isFullscreenPresented = true
                        }
                    }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(L10n.CardDetail.openFullscreen)
            .accessibilityHint(L10n.CardDetail.fullscreenHint)
            .accessibilityIdentifier("cardLens.artwork")
            .accessibilityAction { isFullscreenPresented = true }
    }

    private func lensIdentity(card: PokemonCard, compact: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            if compact {
                lensTitle(card, compact: true)
                lensIdentifier(card)
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: PTLSpacing.sm) {
                        lensTitle(card, compact: false)
                            .fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: PTLSpacing.xs)
                        lensPrice()
                    }
                    VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                        lensTitle(card, compact: false)
                        lensPrice()
                    }
                }
                HStack(spacing: PTLSpacing.sm) {
                    lensIdentifier(card)
                    Spacer(minLength: PTLSpacing.xs)
                    lensCollectionButton(card)
                }
                if let language = card.images.artworkLanguage, language != card.language {
                    Text(verbatim: "Immagine \(language.shortCode)")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
                if let rarity = CardPrintingPresentation.rarityLabel(for: card) {
                    HStack(spacing: PTLSpacing.xs) {
                        Text(rarity).font(.footnote.weight(.semibold))
                        if let symbol = CardPrintingPresentation.raritySymbol(for: card) {
                            CardRarityMark(symbol: symbol)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
                if let finish = CardPrintingPresentation.finishLabel(for: card) {
                    Text(verbatim: "\(L10n.MyCollection.Filter.finish): \(finish)")
                        .font(.footnote)
                        .foregroundStyle(appTheme.palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                let details = [
                    card.cardType.italianName, card.pokemonDetails?.italianStage, card.regulationMark.map { "Reg. \($0)" }
                ].compactMap { $0 }
                Text(verbatim: details.joined(separator: " · "))
                    .font(.footnote)
                    .foregroundStyle(appTheme.palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func lensTitle(_ card: PokemonCard, compact: Bool) -> some View {
        Text(card.name)
            .font(compact ? .headline : .title2.weight(.semibold))
            .foregroundStyle(appTheme.palette.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private func lensIdentifier(_ card: PokemonCard) -> some View {
        Text(verbatim: CardPrintingPresentation.identifier(for: card))
            .font(.subheadline)
            .foregroundStyle(appTheme.palette.textSecondary)
            .accessibilityIdentifier("cardLens.identity")
    }

    @ViewBuilder
    private func lensPrice() -> some View {
        if let offer = inlineMinimumListing {
            let price = offer.amount.formatted(.currency(code: offer.currencyCode))
            Button { presentLens(.market) } label: {
                HStack(spacing: 4) {
                    Text(verbatim: String(format: String(localized: "card_detail.pricing.inlineFrom"), price))
                        .font(.footnote.weight(.semibold))
                        .monospacedDigit()
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(appTheme.palette.textSecondary)
                        .accessibilityHidden(true)
                }
                .foregroundStyle(appTheme.palette.textPrimary)
                .fixedSize(horizontal: true, vertical: false)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(L10n.CardDetail.lensMarket)
            .accessibilityIdentifier("cardLens.price")
        }
    }

    private func lensCollectionButton(_ card: PokemonCard) -> some View {
        let count = viewModel.copiesCount(for: card)
        return Button { presentLens(.collection) } label: {
            Image(systemName: "rectangle.stack.badge.plus")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(appTheme.palette.accentText)
                .frame(width: 38, height: 38)
                .glassEffect(.regular.interactive(), in: Circle())
                .overlay(alignment: .bottomTrailing) {
                    if count > 0 {
                        Text(count, format: .number)
                            .font(.caption2.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(appTheme.palette.background)
                            .padding(.horizontal, 3)
                            .frame(minWidth: 16, minHeight: 16)
                            .background(appTheme.palette.accentText, in: Capsule())
                            .overlay { Capsule().strokeBorder(appTheme.palette.background, lineWidth: 1) }
                            .offset(x: 3, y: 3)
                    }
                }
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.Common.Accessibility.ownedCopies(name: card.name, count: count))
        .accessibilityHint(L10n.CardDetail.collection)
        .accessibilityIdentifier("cardLens.copies")
    }

    @ToolbarContentBuilder
    var lensToolbar: some ToolbarContent {
        if viewModel.card != nil {
            ToolbarItem(placement: .topBarTrailing) {
                Button { presentLens(.play) } label: {
                    Image(systemName: "info.circle")
                }
                .accessibilityLabel(L10n.CardDetail.lensSheet)
                .accessibilityIdentifier("cardLens.sheet")
            }
        }
    }

    private func presentLens(_ section: CardLensSection) {
        activeSection = nil
        lensDetent = .large
        lensRequest = section
    }

    @ViewBuilder
    var fullscreenArtwork: some View {
        if let card = viewModel.card {
            CardDetailFullscreenSheet(
                card: card,
                options: viewModel.printingGroups.flatMap { group in
                    group.variants.map { variant in
                        CardFullscreenVariantOption(
                            card: variant,
                            title: CardPrintingPresentation.railTitle(for: variant, among: group.variants)
                        )
                    }
                },
                onSelection: viewModel.selectPrinting
            )
        }
    }

    // MARK: - Indice

    func lensSheet(card: PokemonCard, initial: CardLensSection) -> some View {
        let selection = activeSection ?? initial
        return NavigationStack {
            VStack(spacing: 0) {
                lensSheetHeader(card: card)
                lensSectionTabs(selection: selection)
                ScrollView {
                    VStack(alignment: .leading, spacing: PTLSpacing.lg) {
                        switch selection {
                        case .collection: lensCollection(card: card)
                        case .play: lensGame(card: card)
                        case .market: pricingContent
                        }
                    }
                    .padding(.horizontal, PTLSpacing.lg)
                    .padding(.vertical, PTLSpacing.lg)
                    .frame(maxWidth: 700)
                    .frame(maxWidth: .infinity, alignment: .center)
                }
                .id(selection)
                .accessibilityIdentifier("cardLens.content.\(selection.rawValue)")
                .refreshable {
                    if selection == .market {
                        await loadPrices(forceCardTraderRefresh: true)
                    }
                }
            }
            .foregroundStyle(appTheme.palette.textPrimary)
            .background(appTheme.palette.background)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: CardDetailRelatedDestination.self) { destination in
                relatedDestination(destination)
            }
        }
        .tint(appTheme.palette.accent)
    }

    func lensSheetHeader(card: PokemonCard) -> some View {
        HStack(alignment: .top, spacing: PTLSpacing.md) {
            Button {
                isSheetFullscreenPresented = true
            } label: {
                CardThumbnailImageView(card: card, bucket: .rowThumbnail)
                    .frame(width: 48, height: 67)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.CardDetail.openFullscreen)
            .accessibilityIdentifier("cardLens.sheetArtwork")
            lensIdentity(card: card, compact: true)
            Spacer(minLength: 0)
            Button {
                lensRequest = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .background(appTheme.palette.surfaceMuted, in: Circle())
                    .foregroundStyle(appTheme.palette.textPrimary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.Common.close)
            .accessibilityIdentifier("cardLens.closeSheet")
        }
        .padding(.horizontal, PTLSpacing.lg)
        .padding(.top, PTLSpacing.lg)
        .padding(.bottom, PTLSpacing.md)
        .frame(maxWidth: 700)
    }

    private func lensSectionTabs(selection: CardLensSection) -> some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                ScrollView(.horizontal) { HStack(spacing: PTLSpacing.lg) { lensSectionButtons(selection: selection) } }
            } else {
                HStack(spacing: 0) { lensSectionButtons(selection: selection) }
            }
        }
        .frame(maxWidth: 700)
        .padding(.horizontal, PTLSpacing.lg)
        .overlay(alignment: .bottom) { Divider().allowsHitTesting(false) }
    }

    private func lensSectionButtons(selection: CardLensSection) -> some View {
        ForEach(CardLensSection.allCases, id: \.self) { section in
            Button {
                activeSection = section
            } label: {
                Text(section.title)
                    .font(.subheadline.weight(selection == section ? .semibold : .regular))
                    .lineLimit(1)
                    .foregroundStyle(
                        selection == section ? appTheme.palette.accentText : appTheme.palette.textSecondary
                    )
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .overlay(alignment: .bottom) {
                        Rectangle()
                            .fill(selection == section ? appTheme.palette.accent : .clear)
                            .frame(height: 2)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selection == section ? .isSelected : [])
            .accessibilityIdentifier("cardLens.tab.\(section.rawValue)")
        }
    }

    @ViewBuilder
    private func lensCollection(card: PokemonCard) -> some View {
        if cardOwnershipRepository != nil {
            Text(L10n.CardDetail.ownedCopies).font(.headline).accessibilityAddTraits(.isHeader)
            ownershipLanguageSelector
            let language = viewModel.selectedOwnershipLanguage
            CardOwnershipCounterRow(
                title: viewModel.variantTitle(for: card),
                copiesCount: viewModel.copiesCount(for: card, language: language),
                isUpdating: viewModel.isUpdatingOwnership,
                onDecrement: { Task { await viewModel.decrementOwnership(for: card, language: language) } },
                onIncrement: { Task { await viewModel.incrementOwnership(for: card, language: language) } }
            )
            .accessibilityIdentifier("cardLens.selectedOwnership")
            trackedLanguageChips(card)
            ownershipError
            if viewModel.variants.count > 1 {
                Divider()
                sectionHeading(L10n.CardDetail.fullscreenVariants, icon: "square.stack.3d.up")
                variantsContent
            }
        }
        CardDeepCollectionSection(
            deepRepository: deepCollectionRepository,
            cardOwnershipRepository: cardOwnershipRepository,
            variants: viewModel.variants,
            copiesCount: viewModel.copiesCount(for:),
            variantTitle: viewModel.variantTitle(for:),
            logger: logger
        )
        .id(card.identity.variantID)
        Divider()
        CardMetadataView(card: card, flat: true)
    }

    @ViewBuilder
    private var ownershipError: some View {
        if let error = viewModel.errorMessage {
            Label(error, systemImage: "exclamationmark.triangle")
                .font(.callout)
                .foregroundStyle(appTheme.palette.warning)
        }
    }

    @ViewBuilder
    private func lensGame(card: PokemonCard) -> some View {
        if let details = card.pokemonDetails, let hp = details.hp {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: PTLSpacing.md))
                : AnyLayout(HStackLayout(alignment: .top, spacing: PTLSpacing.lg))
            layout {
                statCell(label: L10n.CardDetail.hp, flat: true) {
                    Text(hp, format: .number).font(PTLTypography.title3)
                }
                statCell(label: L10n.CardDetail.type, flat: true) {
                    energyRow(types: details.types).accessibilityLabel(details.types.map(\.italianName).joined(separator: ", "))
                }
            }
        }
        if !card.rules.isEmpty {
            movesCard(card: card)
        }
        if let details = card.pokemonDetails {
            Divider()
            defenseStats(details: details, includeIdentity: details.hp == nil)
        }
        pokedexSection(card: card)
        if viewModel.showsDeckUsage {
            sectionHeading(L10n.CardDetail.Section.decks, icon: "square.stack.3d.up")
            decksContent
        }
        if card.pokemonDetails == nil, card.rules.isEmpty {
            Text(L10n.CardDetail.noCardText)
                .foregroundStyle(appTheme.palette.textSecondary)
        }
    }

    func defenseStats(details: PokemonDetails, includeIdentity: Bool) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.md) {
            HStack(alignment: .firstTextBaseline, spacing: PTLSpacing.sm) {
                Text(L10n.CardDetail.statistics)
                    .font(PTLTypography.headline)
                    .accessibilityAddTraits(.isHeader)
                if let mark = viewModel.card?.regulationMark {
                    Spacer(minLength: PTLSpacing.xs)
                    Text(verbatim: "Reg. \(mark)")
                        .font(PTLTypography.caption)
                        .accessibilityLabel("\(L10n.CardDetail.regulationMark): \(mark)")
                }
            }
            LazyVGrid(
                columns: dynamicTypeSize.isAccessibilitySize
                    ? [GridItem(.flexible())]
                    : [GridItem(.flexible()), GridItem(.flexible())],
                spacing: PTLSpacing.md
            ) {
                if includeIdentity {
                    statCell(label: L10n.CardDetail.hp) {
                        Text(details.hp.map(String.init) ?? "—")
                            .font(PTLTypography.subheadlineSemibold)
                    }
                    statCell(label: L10n.CardDetail.type) { energyRow(types: details.types) }
                }
                statCell(label: L10n.CardDetail.weakness) { weaknessContent(details.weakness) }
                statCell(label: L10n.CardDetail.retreat) { retreatContent(details.retreatCost) }
            }
        }
        .foregroundStyle(appTheme.palette.textPrimary)
    }
}

/// Card-printing symbols retain their printed ink colors even on a dark
/// app theme. A tiny neutral backing keeps black ink legible.
private struct CardRarityMark: View {
    let symbol: CardPrintingPresentation.RaritySymbol
    @ScaledMetric(relativeTo: .caption2) private var symbolSize = 9.5

    private var glyph: String {
        switch symbol {
        case .circle: "circle.fill"
        case .diamond: "diamond.fill"
        default: "star.fill"
        }
    }

    private var count: Int {
        switch symbol {
        case .doubleStar, .silverStars, .doubleGoldStar, .megaAttack: 2
        case .tripleGoldStar: 3
        default: 1
        }
    }

    private func ink(at index: Int) -> Color {
        switch symbol {
        case .silverStars: Color(red: 0.43, green: 0.47, blue: 0.51)
        case .goldStar, .doubleGoldStar, .tripleGoldStar: Color(red: 0.72, green: 0.45, blue: 0.05)
        case .aceSpecStar: Color(red: 0.89, green: 0.01, blue: 0.47)
        case .megaAttack: index == 0 ? Color(red: 0.88, green: 0.36, blue: 0.66) : Color(red: 0.18, green: 0.63, blue: 0.38)
        default: .black
        }
    }

    var body: some View {
        HStack(spacing: 2) {
            if symbol == .megaHyper {
                megaHyperMark
            } else {
                ForEach(0..<count, id: \.self) { index in
                    Image(systemName: glyph)
                        .font(.system(size: symbolSize, weight: .medium))
                        .foregroundStyle(ink(at: index))
                }
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        .background(Color(red: 0.87, green: 0.90, blue: 0.92), in: RoundedRectangle(cornerRadius: 3))
        .accessibilityHidden(true)
    }
    /// Reconstructs the printed MHR shape as two nested four-point stars
    /// (not an unrelated five-point system glyph). The gold field and dark
    /// olive border match the MEG187 print and official checklist legend.
    private var megaHyperMark: some View {
        let outline = Color(red: 0.25, green: 0.30, blue: 0.04)
        return ZStack {
            MegaRarityStar()
                .fill(Color(red: 0.88, green: 0.79, blue: 0.27))
            MegaRarityStar()
                .strokeBorder(outline, lineWidth: 0.9)
            MegaRarityStar()
                .fill(outline)
                .scaleEffect(0.45)
        }
        .frame(width: symbolSize, height: symbolSize)
    }
}

/// Four symmetric points with concave diagonal valleys. The inset respects
/// the stroke width rather than clipping the four tips at tiny badge sizes.
private struct MegaRarityStar: InsettableShape {
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let points: [(CGFloat, CGFloat)] = [
            (0.5, 0), (0.65, 0.35), (1, 0.5), (0.65, 0.65),
            (0.5, 1), (0.35, 0.65), (0, 0.5), (0.35, 0.35)
        ]
        var path = Path()
        for (index, point) in points.enumerated() {
            let p = CGPoint(x: r.minX + point.0 * r.width, y: r.minY + point.1 * r.height)
            if index == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }

    func inset(by amount: CGFloat) -> some InsettableShape {
        var shape = self
        shape.insetAmount += amount
        return shape
    }
}
