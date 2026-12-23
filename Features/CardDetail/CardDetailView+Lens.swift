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
                if viewModel.lensPrintings.count > 1 { printingRail(card: card) }
                ownershipError
            }
            .padding(.horizontal, PTLSpacing.md)
            .padding(.vertical, PTLSpacing.sm)
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("cardLens.viewer")
        .safeAreaInset(edge: .bottom, spacing: 0) { lensActions(card: card) }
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
                RadialGradient(
                    colors: [appTheme.palette.accentSoft, appTheme.palette.background],
                    center: .center, startRadius: 12, endRadius: 210
                )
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
            Text(card.name)
                .font(compact ? .headline : .title2.weight(.semibold))
                .foregroundStyle(appTheme.palette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: CardPrintingPresentation.identifier(for: card))
                .font(.subheadline)
                .foregroundStyle(appTheme.palette.textSecondary)
            if !compact {
                if let language = card.images.artworkLanguage, language != card.language {
                    Text(verbatim: "Immagine \(language.shortCode)")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
                let rarity = CardPrintingPresentation.rarityLabel(for: card)
                let finish = CardPrintingPresentation.finishLabel(for: card)
                if let rarity {
                    Text(rarity).font(.footnote.weight(.semibold))
                }
                if let finish {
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
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("cardLens.identity")
    }

    private func printingRail(card: PokemonCard) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            ViewThatFits(in: .horizontal) {
                HStack { printingRailTitle; Spacer(); comparisonButton(card: card) }
                VStack(alignment: .leading) { printingRailTitle; comparisonButton(card: card) }
            }
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: PTLSpacing.md) {
                    ForEach(viewModel.lensPrintings, id: \.identity.variantID) { printing in
                        lensPrintingButton(printing, isSelected: printing.identity.variantID == card.identity.variantID)
                    }
                }
                .padding(2)
            }
            .scrollIndicators(.hidden)
        }
    }

    private var printingRailTitle: some View {
        Text(L10n.CardDetail.printings)
            .font(.headline)
            .accessibilityAddTraits(.isHeader)
    }

    private func comparisonButton(card: PokemonCard) -> some View {
        Button {
            guard let alternate = viewModel.lensPrintings.first(where: {
                $0.identity.variantID != card.identity.variantID
            }) else { return }
            comparisonSelection = nil
            comparisonRequest = CardComparisonRequest(printing: alternate)
        } label: {
            Label(L10n.CardDetail.lensCompare, systemImage: "rectangle.split.2x1")
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .foregroundStyle(appTheme.palette.accentText)
        .accessibilityIdentifier("cardLens.compare")
    }

    private func lensPrintingButton(_ printing: PokemonCard, isSelected: Bool) -> some View {
        Button {
            viewModel.selectPrinting(printing)
        } label: {
            VStack(spacing: PTLSpacing.xs) {
                CardThumbnailImageView(card: printing, bucket: .rowThumbnail)
                    .frame(width: 52, height: 72)
                    .padding(3)
                    .overlay {
                        RoundedRectangle(cornerRadius: 9)
                            .strokeBorder(isSelected ? appTheme.palette.accent : .clear, lineWidth: 2)
                    }
                Text(verbatim: CardPrintingPresentation.identifier(for: printing, short: true))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(isSelected ? appTheme.palette.accentText : appTheme.palette.textSecondary)
                if let subtitle = CardPrintingPresentation.railSubtitle(for: printing, among: viewModel.lensPrintings) {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(appTheme.palette.textSecondary)
                        .frame(maxWidth: 90)
                        .lineLimit(2)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(CardPrintingPresentation.railTitle(for: printing, among: viewModel.lensPrintings))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("cardLens.printing.\(printing.identity.variantID)")
    }

    private func lensActions(card: PokemonCard) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: PTLSpacing.xs))
            : AnyLayout(HStackLayout(spacing: PTLSpacing.md))
        return layout { lensActionButtons(card: card) }
        .buttonBorderShape(.capsule)
        .padding(.horizontal, PTLSpacing.md)
        .padding(.vertical, PTLSpacing.sm)
        .frame(maxWidth: 700)
        .frame(maxWidth: .infinity)
        .background(appTheme.palette.surface)
        .overlay(alignment: .top) { Divider() }
    }

    @ViewBuilder
    private func lensActionButtons(card: PokemonCard) -> some View {
        Button {
            presentLens(.collection)
        } label: {
            let language = viewModel.selectedOwnershipLanguage
            Label {
                let count = viewModel.copiesCount(for: card, language: language)
                Text(verbatim: "\(L10n.MyCollection.copiesBadge(count)) · \(language.shortCode)")
                    .monospacedDigit()
                    .accessibilityLabel(L10n.Common.Accessibility.ownedCopies(name: card.name, count: count))
                    .accessibilityValue(language.localizedName)
            } icon: {
                Image(systemName: "square.stack")
            }
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.bordered)
        .accessibilityIdentifier("cardLens.copies")

        Button {
            presentLens(.play)
        } label: {
            Label(L10n.CardDetail.lensSheet, systemImage: "info.circle")
                .foregroundStyle(appTheme.palette.onAccent)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.borderedProminent)
        .accessibilityIdentifier("cardLens.sheet")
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
                options: viewModel.lensPrintings.map { variant in
                    CardFullscreenVariantOption(
                        card: variant,
                        title: CardPrintingPresentation.railTitle(for: variant, among: viewModel.lensPrintings)
                    )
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
                sectionHeading(L10n.CardDetail.printings, icon: "square.stack.3d.up")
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
