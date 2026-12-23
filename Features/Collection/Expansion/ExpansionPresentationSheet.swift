import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import SwiftUI

struct ExpansionPresentationSheet: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Binding private var presentation: ExpansionPresentation
    @State private var draft: ExpansionPresentation

    private let sampleSlots: [CardCollectionSlot]
    private let ownedSlotIDs: Set<String>
    private var palette: PTLColors.ThemePalette { appTheme.palette }

    init(presentation: Binding<ExpansionPresentation>, sampleSlots: [CardCollectionSlot], ownedSlotIDs: Set<String>) {
        _presentation = presentation
        _draft = State(initialValue: presentation.wrappedValue)
        self.sampleSlots = sampleSlots
        self.ownedSlotIDs = ownedSlotIDs
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: PTLSpacing.lg) {
                    layoutPicker
                    switch draft.layout {
                    case .grid: gridOptions
                    case .list: listOptions
                    case .binder: binderOptions
                    }
                    option("expansion.presentation.gray_missing_artwork", isOn: $draft.graysMissingArtwork, id: "grayMissingArtwork")
                    preview
                    Text(String(localized: "expansion.presentation.preferences_hint"))
                        .font(.footnote)
                        .foregroundStyle(palette.textSecondary)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, PTLSpacing.md)
                .padding(.top, PTLSpacing.sm)
                .padding(.bottom, PTLSpacing.xl)
            }
            .background(palette.background)
            .navigationTitle(Text(String(localized: "expansion.presentation.title")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) {
                        dismiss()
                    } label: {
                        Label(L10n.Common.cancel, systemImage: "xmark")
                            .labelStyle(.iconOnly)
                    }
                    .tint(palette.textSecondary)
                    .accessibilityIdentifier("expansion.presentation.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.Common.done) {
                        presentation = draft
                        dismiss()
                    }
                    .tint(palette.accentText)
                    .accessibilityIdentifier("expansion.presentation.done")
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var layoutPicker: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            sectionHeading("expansion.presentation.this_expansion")
            Picker(
                L10n.Common.view,
                selection: $draft.layout
            ) {
                Text(ExpansionPresentationText.grid).tag(ExpansionCardLayout.grid)
                Text(L10n.Common.layoutList).tag(ExpansionCardLayout.list)
                Text(String(localized: "expansion.presentation.binder")).tag(ExpansionCardLayout.binder)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("expansion.presentation.layout")
        }
    }

    private var gridOptions: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            pickerRow("expansion.presentation.columns") {
                Picker("expansion.presentation.columns", selection: $draft.grid.columns) {
                    ForEach(2...4, id: \.self) { columns in
                        Text(columns.formatted()).tag(columns)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(idealWidth: 134, maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : 156)
                .accessibilityIdentifier("expansion.presentation.grid.columns")
            }
            sectionHeading("expansion.presentation.under_card")
            fields {
                option("expansion.presentation.name", isOn: $draft.grid.showName, id: "grid.name")
                option("expansion.presentation.number", isOn: $draft.grid.showNumber, id: "grid.number")
                option("expansion.presentation.set_code", isOn: $draft.grid.showSetCode, id: "grid.setCode")
                option("expansion.presentation.ownership", isOn: $draft.grid.showOwnership, id: "grid.ownership")
                option("expansion.presentation.price", isOn: $draft.grid.priceVisible, id: "grid.price")
            }
        }
    }

    private var listOptions: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            pickerRow("expansion.presentation.density") {
                Picker("expansion.presentation.density", selection: $draft.list.isCompact) {
                    Text(String(localized: "expansion.presentation.compact")).tag(true)
                    Text(String(localized: "expansion.presentation.spacious")).tag(false)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(idealWidth: 166, maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : 210)
                .accessibilityIdentifier("expansion.presentation.list.density")
            }
            sectionHeading("expansion.presentation.row_fields")
            fields {
                option("expansion.presentation.name", isOn: $draft.list.showName, id: "list.name")
                option("expansion.presentation.number", isOn: $draft.list.showNumber, id: "list.number")
                option("expansion.presentation.set_code", isOn: $draft.list.showSetCode, id: "list.setCode")
                option("expansion.presentation.finish", isOn: $draft.list.showFinish, id: "list.finish")
                option("expansion.presentation.price", isOn: $draft.list.showPrice, id: "list.price")
                option("expansion.presentation.quantity", isOn: $draft.list.showQuantity, id: "list.quantity")
                option("expansion.presentation.quick_edit", isOn: $draft.list.quickEdit, id: "list.quickEdit")
            }
        }
    }

    private var binderOptions: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            sectionHeading("expansion.presentation.pockets")
            BinderPocketPicker(selection: $draft.binder.pocketsPerPage)

            sectionHeading("expansion.presentation.first_page")
            Picker("expansion.presentation.first_page", selection: $draft.binder.skipFirstPage) {
                Text(String(localized: "expansion.presentation.use_first_page")).tag(false)
                Text(String(localized: "expansion.presentation.skip_first_page")).tag(true)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(idealWidth: 162, maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : 210)
            .accessibilityIdentifier("expansion.presentation.binder.firstPage")

            fields {
                option(
                    "expansion.presentation.remember_page",
                    isOn: $draft.binder.rememberPage,
                    id: "binder.rememberPage"
                )
            }
        }
    }

    @ViewBuilder
    private func pickerRow<Content: View>(_ key: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        let title = Text(key)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(palette.textPrimary)
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                title
                content()
            }
        } else {
            HStack(spacing: PTLSpacing.sm) {
                title
                Spacer(minLength: PTLSpacing.xs)
                content()
            }
        }
    }

    private func sectionHeading(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .textCase(.uppercase)
            .tracking(0.65)
            .foregroundStyle(palette.textSecondary)
            .accessibilityAddTraits(.isHeader)
    }

    private func fields<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        LazyVGrid(
            columns: [GridItem(dynamicTypeSize.isAccessibilitySize ? .flexible() : .adaptive(minimum: 155), spacing: PTLSpacing.md)],
            alignment: .leading,
            spacing: 0,
            content: content
        )
    }

    private func option(_ title: LocalizedStringKey, isOn: Binding<Bool>, id: String) -> some View {
        VStack(spacing: 0) {
            Divider().overlay(palette.border.opacity(0.5))
            Toggle(isOn: isOn) {
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .tint(palette.accent)
            .frame(minHeight: 44)
            .padding(.vertical, PTLSpacing.xxs)
            .accessibilityIdentifier("expansion.presentation.\(id)")
        }
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            sectionHeading("expansion.presentation.preview")
            ExpansionPresentationPreview(presentation: draft, sampleSlots: sampleSlots, ownedSlotIDs: ownedSlotIDs)
                .frame(maxWidth: .infinity)
                .padding(PTLSpacing.sm)
                .background(palette.surfaceMuted, in: RoundedRectangle(cornerRadius: appTheme.cornerRadius))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("expansion.presentation.preview")
        }
    }
}

private struct BinderPocketPicker: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Binding var selection: Int

    private let primaryValues = [4, 9, 12, 16]
    private var additionalValues: [Int] { ExpansionBinderOptions.pocketChoices.filter { !primaryValues.contains($0) } }

    var body: some View {
        switch dynamicTypeSize {
        case .accessibility1, .accessibility2, .accessibility3, .accessibility4, .accessibility5:
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 135), spacing: PTLSpacing.xs)], spacing: PTLSpacing.xs) {
                ForEach(ExpansionBinderOptions.pocketChoices, id: \.self, content: pocketButton)
            }
        default:
            HStack(spacing: PTLSpacing.xs) {
                ForEach(primaryValues, id: \.self, content: pocketButton)
                additionalMenu
            }
        }
    }

    private func pocketButton(_ value: Int) -> some View {
        Button {
            selection = value
        } label: {
            pocketLabel(value)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(selection == value ? appTheme.palette.accentSoft : appTheme.palette.surfaceMuted,
                            in: RoundedRectangle(cornerRadius: PTLCornerRadius.md))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selection == value ? [.isSelected] : [])
        .accessibilityIdentifier("expansion.presentation.binder.pockets.\(value)")
    }

    private var additionalMenu: some View {
        Menu {
            ForEach(additionalValues, id: \.self) { value in
                Button {
                    selection = value
                } label: {
                    if selection == value {
                        Label(pocketTitle(value), systemImage: "checkmark")
                    } else {
                        Text(pocketTitle(value))
                    }
                }
                .accessibilityIdentifier("expansion.presentation.binder.pockets.\(value)")
            }
        } label: {
            Group {
                if additionalValues.contains(selection) {
                    pocketLabel(selection)
                } else {
                    Text(String(localized: "expansion.presentation.more_pockets"))
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .foregroundStyle(appTheme.palette.accentText)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(
                additionalValues.contains(selection) ? appTheme.palette.accentSoft : appTheme.palette.surfaceMuted,
                in: RoundedRectangle(cornerRadius: PTLCornerRadius.md)
            )
        }
        .accessibilityIdentifier("expansion.presentation.binder.more")
    }

    private func pocketLabel(_ value: Int) -> some View {
        VStack(spacing: PTLSpacing.xxs) {
            Text(value.formatted())
                .font(.subheadline.weight(.semibold))
            Text(dimensionsString(value))
                .font(.caption2)
        }
        .monospacedDigit()
        .foregroundStyle(selection == value ? appTheme.palette.accentText : appTheme.palette.textSecondary)
    }

    private func pocketTitle(_ value: Int) -> String {
        "\(value.formatted()) · \(dimensionsString(value))"
    }

    private func dimensionsString(_ value: Int) -> String {
        let dimensions = ExpansionBinderOptions.dimensions(for: value)
        return "\(dimensions.columns.formatted())×\(dimensions.rows.formatted())"
    }
}

private struct ExpansionPresentationPreview: View {
    @Environment(\.appTheme) private var appTheme
    let presentation: ExpansionPresentation
    let sampleSlots: [CardCollectionSlot]
    let ownedSlotIDs: Set<String>

    private var palette: PTLColors.ThemePalette { appTheme.palette }

    var body: some View {
        if sampleSlots.isEmpty {
            Text(String(localized: "expansion.presentation.no_preview"))
                .font(.footnote)
                .foregroundStyle(palette.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 66)
        } else {
            switch presentation.layout {
            case .grid: gridPreview
            case .list:
                if let slot = sampleSlots.first { listPreview(slot) }
            case .binder: binderPreview
            }
        }
    }

    private var gridPreview: some View {
        let options = presentation.grid
        let columns = options.effectiveColumns
        return LazyVGrid(columns: tracks(columns, spacing: PTLSpacing.xs), alignment: .leading, spacing: 0) {
            ForEach(sampleSlots.prefix(columns)) { slot in
                let card = slot.representativeCard
                VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                    artwork(slot)
                    if options.showName {
                        Text(verbatim: card.name)
                            .font(.caption.weight(.semibold))
                    }
                    if options.showNumber || options.showSetCode || options.showOwnership {
                        HStack(spacing: PTLSpacing.xxs) {
                            if options.showSetCode || options.showNumber {
                                Text(verbatim: numberLine(
                                    card, includeNumber: options.showNumber, includeCode: options.showSetCode
                                ))
                                .font(.caption2.monospacedDigit())
                            }
                            if options.showOwnership {
                                Image(systemName: "checkmark.circle")
                                    .font(.caption2)
                                    .accessibilityHidden(true)
                            }
                        }
                        .foregroundStyle(palette.textSecondary)
                    }
                    if options.priceVisible {
                        Text(verbatim: "—")
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(palette.textSecondary)
                            .accessibilityLabel(ExpansionPresentationText.noPrice)
                    }
                }
                .lineLimit(1)
                .foregroundStyle(palette.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func listPreview(_ slot: CardCollectionSlot) -> some View {
        let options = presentation.list
        let card = slot.representativeCard
        let metadata = [
            numberLine(card, includeNumber: options.showNumber, includeCode: options.showSetCode),
            options.showFinish ? (card.foil?.italianTypeName ?? "—") : ""
        ].filter { !$0.isEmpty }.joined(separator: " · ")

        return HStack(spacing: PTLSpacing.sm) {
            artwork(slot)
                .frame(width: options.isCompact ? 35 : 47)
            VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                if options.showName {
                    Text(verbatim: card.name).font(.subheadline.weight(.semibold))
                }
                if !metadata.isEmpty {
                    Text(verbatim: metadata).font(.caption).foregroundStyle(palette.textSecondary)
                }
                if options.showPrice {
                    Text(verbatim: "—")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.accentText)
                        .accessibilityLabel(Text(String(localized: "expansion.presentation.price")))
                }
            }
            Spacer(minLength: PTLSpacing.xxs)
            HStack(spacing: PTLSpacing.xs) {
                if options.quickEdit { quickEditIcon("minus") }
                if options.showQuantity {
                    Text(verbatim: "—")
                        .font(.caption.monospacedDigit())
                        .accessibilityLabel(Text(String(localized: "expansion.presentation.quantity")))
                }
                if options.quickEdit { quickEditIcon("plus") }
            }
            .foregroundStyle(palette.textSecondary)
        }
        .padding(.vertical, options.isCompact ? PTLSpacing.xxs : PTLSpacing.xs)
        .foregroundStyle(palette.textPrimary)
    }

    private var binderPreview: some View {
        let options = presentation.binder
        let columns = options.columns
        let rows = options.rows
        let maximumHeight: CGFloat = 179
        let spacing: CGFloat = 3
        let artworkWidth = ((maximumHeight - CGFloat(rows - 1) * spacing) / CGFloat(rows)) * 0.716

        return VStack(spacing: PTLSpacing.xs) {
            Text(options.skipFirstPage ? LocalizedStringKey("expansion.presentation.page_two") : "expansion.presentation.page_one")
                .font(.caption.weight(.medium))
                .foregroundStyle(palette.textSecondary)

            LazyVGrid(columns: tracks(columns, spacing: spacing), spacing: spacing) {
                ForEach(0..<(columns * rows), id: \.self) { index in
                    if index < 9, sampleSlots.indices.contains(index) {
                        let slot = sampleSlots[index]
                        artwork(slot)
                    } else {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(palette.surfaceMuted)
                            .overlay {
                                RoundedRectangle(cornerRadius: 3)
                                    .strokeBorder(palette.border, style: StrokeStyle(lineWidth: 0.5, dash: [2, 2]))
                            }
                            .aspectRatio(0.716, contentMode: .fit)
                            .accessibilityHidden(true)
                    }
                }
            }
            .frame(maxWidth: CGFloat(columns) * artworkWidth + CGFloat(columns - 1) * spacing)
            .padding(PTLSpacing.xs)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: PTLCornerRadius.md))
        }
        .frame(maxWidth: .infinity)
    }

    private func tracks(_ columns: Int, spacing: CGFloat) -> [GridItem] {
        Array(repeating: GridItem(.flexible(minimum: 0), spacing: spacing, alignment: .top), count: columns)
    }

    private func artwork(_ slot: CardCollectionSlot) -> some View {
        let card = slot.representativeCard
        return CardThumbnailImageView(card: card)
            .saturation(ExpansionPresentation.desaturatesArtwork(
                enabled: presentation.graysMissingArtwork, isOwned: ownedSlotIDs.contains(slot.id)
            ) ? 0 : 1)
            .aspectRatio(0.716, contentMode: .fit)
            .accessibilityLabel(Text(verbatim: card.name))
    }

    private func quickEditIcon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.caption2.weight(.semibold))
            .frame(width: 24, height: 24)
            .background(palette.surface, in: Circle())
            .accessibilityHidden(true)
    }

    private func numberLine(_ card: PokemonCard, includeNumber: Bool, includeCode: Bool) -> String {
        [
            includeCode ? (card.setAbbreviation.isEmpty ? card.setCode.uppercased() : card.setAbbreviation) : "",
            includeNumber ? card.collectorNumber.full : ""
        ].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
