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
            VStack(alignment: .leading, spacing: PTLSpacing.xl) {
                lensArtwork(card: card)
                lensIdentity(card: card)
                if viewModel.lensPrintings.count > 1 { printingRail(card: card) }
                ownershipError
            }
            .padding(.horizontal, PTLSpacing.md)
            .padding(.vertical, PTLSpacing.lg)
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("cardLens.viewer")
        .safeAreaInset(edge: .bottom, spacing: 0) { lensActions(card: card) }
        .tint(appTheme.palette.accent)
        .refreshable { await loadPrices(forceCardTraderRefresh: true) }
    }

    private func lensArtwork(card: PokemonCard) -> some View {
        Button {
            isFullscreenPresented = true
        } label: {
            CardThumbnailImageView(card: card, bucket: .detail)
                .frame(maxWidth: 265)
                .aspectRatio(5.0 / 7.0, contentMode: .fit)
                .ptlShadow(.card)
                .padding(.horizontal, PTLSpacing.lg)
                .padding(.vertical, PTLSpacing.md)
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
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.CardDetail.openFullscreen)
        .accessibilityHint(L10n.CardDetail.fullscreenHint)
        .accessibilityIdentifier("cardLens.artwork")
    }

    private func lensIdentity(card: PokemonCard, compact: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            Text(card.name)
                .font(compact ? .headline : .title2.weight(.semibold))
                .foregroundStyle(appTheme.palette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: "\(card.setAbbreviation) · \(card.collectorNumber.full)")
                .font(.subheadline)
                .foregroundStyle(appTheme.palette.textSecondary)
            let details = [
                card.cardType.italianName, card.pokemonDetails?.italianStage, card.rarity?.italianName,
                card.foil?.italianTypeName, card.regulationMark.map { "Reg. \($0)" }
            ].compactMap { $0 }
            if !compact, !details.isEmpty {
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
        VStack(alignment: .leading, spacing: PTLSpacing.md) {
            ViewThatFits(in: .horizontal) {
                HStack { printingRailTitle; Spacer(); comparisonButton(card: card) }
                VStack(alignment: .leading) { printingRailTitle; comparisonButton(card: card) }
            }
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: PTLSpacing.md) {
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
                    .frame(width: 58, height: 81)
                    .padding(3)
                    .overlay {
                        RoundedRectangle(cornerRadius: 9)
                            .strokeBorder(isSelected ? appTheme.palette.accent : .clear, lineWidth: 2)
                    }
                Text(printing.collectorNumber.numerator)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(isSelected ? appTheme.palette.accentText : appTheme.palette.textSecondary)
                Text(viewModel.variantTitle(for: printing))
                    .font(.caption2)
                    .foregroundStyle(appTheme.palette.textSecondary)
                    .frame(width: 72)
                    .lineLimit(2)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(printing.collectorNumber.full) · \(viewModel.variantTitle(for: printing))")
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
                    CardFullscreenVariantOption(card: variant, title: viewModel.variantTitle(for: variant))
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

    // MARK: - Confronto

    func comparisonSheet(initial: PokemonCard) -> some View {
        let alternate = comparisonSelection ?? initial
        return NavigationStack {
            ScrollView {
                if let current = viewModel.card {
                    VStack(alignment: .leading, spacing: PTLSpacing.xl) {
                        LazyVGrid(
                            columns: comparisonColumns,
                            alignment: .leading,
                            spacing: PTLSpacing.lg
                        ) {
                            comparedPrinting(current)
                            comparedPrinting(alternate)
                        }
                        Picker(L10n.CardDetail.printings, selection: Binding(
                            get: { comparisonSelection ?? initial },
                            set: { comparisonSelection = $0 }
                        )) {
                            ForEach(viewModel.lensPrintings.filter { $0.identity.variantID != current.identity.variantID },
                                    id: \.identity.variantID) { printing in
                                Text(printingLabel(printing)).tag(printing)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                    .padding(PTLSpacing.lg)
                    .frame(maxWidth: 700)
                    .frame(maxWidth: .infinity)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Button {
                        viewModel.selectPrinting(alternate)
                        comparisonRequest = nil
                    } label: {
                        Text(L10n.CardDetail.lensOpenPrinting)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("cardLens.openComparedPrinting")
                    .padding(PTLSpacing.md)
                    .frame(maxWidth: 700)
                    .frame(maxWidth: .infinity)
                    .background(appTheme.palette.surface)
                    .overlay(alignment: .top) { Divider() }
            }
            .background(appTheme.palette.background)
            .navigationTitle(L10n.CardDetail.lensCompare)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Common.close) { comparisonRequest = nil }
                }
            }
        }
        .accessibilityIdentifier("cardLens.comparison")
    }

    private var comparisonColumns: [GridItem] {
        Array(
            repeating: GridItem(.flexible(minimum: 0), spacing: PTLSpacing.md, alignment: .top),
            count: dynamicTypeSize.isAccessibilitySize ? 1 : 2
        )
    }

    private func comparedPrinting(_ card: PokemonCard) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            CardThumbnailImageView(card: card, bucket: .detail)
                .aspectRatio(5.0 / 7.0, contentMode: .fit)
                .frame(maxWidth: 220)
                .ptlShadow(.card)
            Text(card.collectorNumber.full).font(.headline.monospacedDigit())
            Text(printingLabel(card, includeNumber: false))
                .font(.footnote)
                .foregroundStyle(appTheme.palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func printingLabel(_ card: PokemonCard, includeNumber: Bool = true) -> String {
        [includeNumber ? card.collectorNumber.full : nil, card.rarity?.italianName, card.foil?.italianTypeName]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

}
