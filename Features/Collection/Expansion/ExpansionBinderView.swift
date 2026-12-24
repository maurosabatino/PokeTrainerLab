import Foundation
import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import SwiftUI

struct CardBrowserBinder<Slot: CardBrowserItem, Destination: View>: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let slots: [Slot]
    let visibleSlotIDs: Set<String>
    let ownedSlotIDs: Set<String>
    let options: ExpansionBinderOptions
    let graysMissingArtwork: Bool
    @Binding var page: Int
    let onOpen: (Slot) -> Void
    let destination: (Slot) -> Destination
    var identifierPrefix = "expansion.binder.slot"
    var knownOwnershipIDs: Set<String>? = nil
    var usesNavigationLink = false
    var onAppearSlot: (Slot) -> Void = { _ in }

    @State private var dragWidth: CGFloat = 0
    @State private var jumpNumber = ""
    @State private var isJumpPresented = false
    @State private var isNumberNotFound = false

    private var pagination: ExpansionBinderPagination {
        ExpansionBinderPagination(
            count: slots.count, pockets: options.pocketsPerPage, skipFirstPage: options.skipFirstPage
        )
    }

    var body: some View {
        VStack(spacing: PTLSpacing.sm) {
            VStack(spacing: PTLSpacing.sm) {
                pageHeader
                pockets
                pageControls
            }
            .padding(PTLSpacing.sm)
            .background(theme.palette.surface, in: RoundedRectangle(cornerRadius: theme.cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: theme.cornerRadius)
                    .strokeBorder(theme.palette.border, lineWidth: 1)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .ptlShadow(.subtle)

            Button {
                jumpNumber = ""
                isNumberNotFound = false
                isJumpPresented = true
            } label: {
                Label(BinderPageL10n.jump, systemImage: "number")
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, PTLSpacing.sm)
                    .frame(minHeight: 44)
                    .background(theme.palette.surfaceMuted, in: Capsule())
            }
            .buttonStyle(.plain)
            .foregroundStyle(theme.palette.accentText)
            .disabled(slots.isEmpty)
            .accessibilityIdentifier("expansion.binder.jump")
        }
        .frame(maxWidth: 540)
        .frame(maxWidth: .infinity)
        .onChange(of: pagination) { old, new in
            let destination = new.preservingAnchor(from: old, page: page)
            if page != destination { page = destination }
        }
        .sheet(isPresented: $isJumpPresented) {
            NavigationStack {
                Form {
                    TextField(identifierPrefix == "expansion.binder.slot" ? BinderPageL10n.numberPrompt
                        : "\(String(localized: "expansion.presentation.set_code")) · \(BinderPageL10n.numberPrompt)", text: $jumpNumber)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .onChange(of: jumpNumber) { _, _ in isNumberNotFound = false }
                        .onSubmit { jumpToNumber() }
                        .accessibilityIdentifier("expansion.binder.jump.input")
                    if isNumberNotFound {
                        Label(BinderPageL10n.numberNotFound, systemImage: "exclamationmark.circle")
                            .foregroundStyle(theme.palette.warning)
                    }
                }
                .navigationTitle(BinderPageL10n.jump)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(L10n.Common.cancel) { isJumpPresented = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(BinderPageL10n.goTo) { jumpToNumber() }
                            .disabled(jumpNumber.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .accessibilityIdentifier("expansion.binder.jump.confirm")
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private var pageHeader: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: PTLSpacing.sm) {
                pageTitle.fixedSize()
                Spacer(minLength: 0)
                pageRange.fixedSize()
            }
            VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                pageTitle
                pageRange
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, PTLSpacing.xxs)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("expansion.binder.page")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: move(by: 1)
            case .decrement: move(by: -1)
            @unknown default: break
            }
        }
    }

    private var pageTitle: some View {
        Text(BinderPageL10n.page(pagination.clamp(page) + 1, total: pagination.pageCount))
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(theme.palette.textPrimary)
            .monospacedDigit()
    }

    @ViewBuilder
    private var pageRange: some View {
        if let lower = pagination.slotIndex(page: page, pocket: 0) {
            let upper = min(lower + pagination.pockets - 1, slots.count - 1)
            let first = number(slots[lower])
            let last = number(slots[upper])
            Text(verbatim: lower == upper ? first : "\(first)–\(last)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(theme.palette.textSecondary)
        } else if pagination.skipFirstPage, pagination.clamp(page) == 0 {
            Text(BinderPageL10n.emptyFirstPage)
                .font(.caption)
                .foregroundStyle(theme.palette.textSecondary)
        }
    }

    private var pockets: some View {
        let spacing = options.columns >= 4 ? PTLSpacing.xxs : PTLSpacing.xs
        return LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: spacing), count: options.columns),
            spacing: spacing
        ) {
            ForEach(0 ..< pagination.pockets, id: \.self) { pocket in
                if let index = pagination.slotIndex(page: page, pocket: pocket) {
                    cardPocket(slots[index])
                } else {
                    pocketPlaceholder()
                        .accessibilityHidden(true)
                }
            }
        }
        .background {
            GeometryReader { proxy in
                Color.clear.preference(key: BinderPageWidthKey.self, value: proxy.size.width)
            }
        }
        .onPreferenceChange(BinderPageWidthKey.self) { dragWidth = $0 }
        .contentShape(Rectangle())
        .simultaneousGesture(pageSwipe)
        .accessibilityIdentifier("expansion.binder.pockets")
    }

    private var pageSwipe: some Gesture {
        DragGesture(minimumDistance: 28)
            .onEnded { value in
                let translation = value.translation
                guard value.startLocation.x > 18, value.startLocation.x < dragWidth - 18,
                      abs(translation.width) >= 52,
                      abs(translation.width) > abs(translation.height) * 1.6 else { return }
                move(by: translation.width < 0 ? 1 : -1)
            }
    }

    private var pageControls: some View {
        HStack(spacing: PTLSpacing.xs) {
            arrow("chevron.backward", label: BinderPageL10n.previous, offset: -1, id: "previous")
            Spacer(minLength: 0)
            Text(BinderPageL10n.browse)
                .font(.caption.weight(.medium))
                .foregroundStyle(theme.palette.textSecondary)
                .multilineTextAlignment(.center)
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            arrow("chevron.forward", label: BinderPageL10n.next, offset: 1, id: "next")
        }
    }

    private func arrow(_ icon: String, label: String, offset: Int, id: String) -> some View {
        let current = pagination.clamp(page)
        let allowed = (0 ..< pagination.pageCount).contains(current + offset)
        return Button {
            move(by: offset)
        } label: {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(allowed ? theme.palette.accentText : theme.palette.textSecondary.opacity(0.6))
                .frame(width: 44, height: 44)
                .background(theme.palette.surfaceMuted, in: Circle())
        }
        .buttonStyle(.plain)
        .disabled(!allowed)
        .accessibilityLabel(label)
        .accessibilityIdentifier("expansion.binder.\(id)")
    }

    @ViewBuilder
    private func cardPocket(_ slot: Slot) -> some View {
        let visible = visibleSlotIDs.contains(slot.id)
        let owned = ownedSlotIDs.contains(slot.id)
        let ownershipKnown = knownOwnershipIDs?.contains(slot.id) ?? true
        if visible {
            Group {
                if usesNavigationLink {
                    NavigationLink { destination(slot) } label: { pocketContent(slot, owned: owned || !ownershipKnown) }
                } else {
                    Button { onOpen(slot) } label: { pocketContent(slot, owned: owned || !ownershipKnown) }
                }
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(owned || !ownershipKnown
                ? "\(number(slot)), \(slot.browserCard.name)"
                : "\(number(slot)), \(L10n.Common.Accessibility.notOwned(name: slot.browserCard.name))")
            .accessibilityIdentifier("\(identifierPrefix).\(slot.id)")
            .onAppear { onAppearSlot(slot) }
        } else {
            pocketContent(slot, owned: owned || !ownershipKnown)
                .opacity(0.27)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func pocketContent(_ slot: Slot, owned: Bool) -> some View {
        if owned {
            pocketArtwork(slot)
        } else {
            pocketArtwork(slot)
                .saturation(graysMissingArtwork ? 0 : 1)
                .opacity(graysMissingArtwork ? 0.55 : 1)
                .overlay {
                    RoundedRectangle(cornerRadius: PTLCardGridLayout.artworkCornerRadius)
                        .strokeBorder(theme.palette.border, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "minus.circle.fill")
                        .font(.caption.weight(.semibold))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(theme.palette.textPrimary, theme.palette.surface)
                        .padding(3)
                        .accessibilityHidden(true)
                }
        }
    }

    private func pocketArtwork(_ slot: Slot) -> some View {
        CardThumbnailImageView(card: slot.browserCard)
            .aspectRatio(PTLCardGridLayout.artworkAspectRatio, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
    }

    private func pocketPlaceholder(number: String? = nil) -> some View {
        let radius: CGFloat = options.columns >= 4 ? 6 : 8
        return RoundedRectangle(cornerRadius: radius)
            .fill(theme.palette.surfaceMuted.opacity(number == nil ? 0.4 : 0.72))
            .overlay {
                RoundedRectangle(cornerRadius: radius)
                    .strokeBorder(
                        theme.palette.border.opacity(0.9),
                        style: StrokeStyle(lineWidth: 1, dash: [3, 3])
                    )
            }
            .aspectRatio(PTLCardGridLayout.artworkAspectRatio, contentMode: .fit)
            .overlay {
                if let number {
                    VStack(spacing: PTLSpacing.xxs) {
                        Text(number)
                            .font((options.columns >= 4 ? Font.caption2 : .subheadline).weight(.semibold))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.66)
                        if options.columns <= 3 {
                            Text(L10n.Collection.Expansion.OwnershipFilter.missing)
                                .font(.caption2)
                                .lineLimit(1)
                                .minimumScaleFactor(0.65)
                        }
                    }
                    .foregroundStyle(theme.palette.textSecondary)
                    .padding(.horizontal, 2)
                    .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
    }

    private func number(_ slot: Slot) -> String {
        slot.browserCard.collectorNumber.numerator
    }

    private func move(by offset: Int) {
        setPage(pagination.clamp(page) + offset)
    }

    private func setPage(_ destination: Int) {
        let clamped = pagination.clamp(destination)
        guard page != clamped else { return }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.15)) {
            page = clamped
        }
    }

    private func jumpToNumber() {
        let query = ExpansionBinderPagination.normalizedNumber(jumpNumber)
        guard !query.isEmpty else { return }
        let indices = slots.indices.filter { index in
            let card = slots[index].browserCard
            let collector = card.collectorNumber
            let numberMatches = ExpansionBinderPagination.normalizedNumber(collector.full) == query
                || ExpansionBinderPagination.normalizedNumber(collector.numerator) == query
            let qualifiedMatches = [card.setAbbreviation, card.setCode].filter { !$0.isEmpty }.contains { set in
                [collector.full, collector.numerator].contains { number in
                    ExpansionBinderPagination.normalizedNumber(set + " " + number) == query
                }
            }
            return numberMatches || qualifiedMatches
        }
        // Number alone is unambiguous in an expansion. Across sets require
        // set+number whenever multiple slots have the same number.
        if let index = indices.first, identifierPrefix == "expansion.binder.slot" || indices.count == 1 {
            setPage(pagination.page(containing: index))
            isJumpPresented = false
        } else {
            isNumberNotFound = true
        }
    }
}

private struct BinderPageWidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private enum BinderPageL10n {
    static let goTo = String(localized: "collection.expansion.binder.go_to")
    static let jump = String(localized: "collection.expansion.binder.jump")
    static let numberPrompt = String(localized: "collection.expansion.binder.number_prompt")
    static let numberNotFound = String(localized: "collection.expansion.binder.number_not_found")
    static let emptyFirstPage = String(localized: "collection.expansion.binder.empty_first_page")
    static let previous = String(localized: "collection.expansion.binder.previous")
    static let next = String(localized: "collection.expansion.binder.next")
    static let browse = String(localized: "collection.expansion.binder.browse")

    static func page(_ current: Int, total: Int) -> String {
        String(
            format: String(localized: "collection.expansion.binder.page_format"),
            Int64(current), Int64(total)
        )
    }
}
