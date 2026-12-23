import SwiftUI
import PokeTrainerLabData
import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem

struct CollectionSlotThumbnailView: View {
    @Environment(\.appTheme) private var appTheme
    let slot: CardCollectionSlot
    let ownershipSummary: CardCollectionSlotOwnershipSummary?
    let isSelectionModeEnabled: Bool
    let isSelected: Bool

    init(
        slot: CardCollectionSlot,
        ownershipSummary: CardCollectionSlotOwnershipSummary? = nil,
        isSelectionModeEnabled: Bool = false,
        isSelected: Bool = false
    ) {
        self.slot = slot
        self.ownershipSummary = ownershipSummary
        self.isSelectionModeEnabled = isSelectionModeEnabled
        self.isSelected = isSelected
    }

    var body: some View {
        // Artwork-first mosaic cell (`PTLCardGridLayout`): the card
        // image fills the whole cell at the shared aspect ratio, so
        // every cell has exactly the same height, and the essential
        // info floats in the discreet bottom overlay instead of
        // taking a text block underneath the artwork.
        cardImageContainer
            .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private var accessibilityLabel: String {
        let name = slot.representativeCard.name
        let ownership: String
        if let ownershipSummary, ownershipSummary.isOwned {
            ownership = L10n.Common.Accessibility.ownedCopies(
                name: name, count: ownershipSummary.totalOwnedCopiesCount
            )
        } else {
            ownership = L10n.Common.Accessibility.notOwned(name: name)
        }
        let selection = isSelectionModeEnabled && isSelected
            ? ", \(L10n.Common.Accessibility.selected)" : ""
        return "\(ownership), \(metadataText)\(selection)"
    }

    private var cardImageContainer: some View {
        // No frame or mat around the card: the artwork sits full-bleed
        // on the cell's single shadow, raised higher when owned.
        // Selection alone keeps an accent border (plus the checkmark);
        // a filled overlay hid the artwork. Badges ride the top edge
        // so the bottom stays free for the info overlay.
        CardThumbnailImageView(card: slot.representativeCard)
            .aspectRatio(PTLCardGridLayout.artworkAspectRatio, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: PTLCardGridLayout.artworkCornerRadius)
                        .strokeBorder(appTheme.palette.accent, lineWidth: 3)
                }
            }
            .overlay(alignment: .top) {
                HStack(alignment: .top, spacing: PTLSpacing.xxs) {
                    if isSelectionModeEnabled {
                        PTLSelectionCheckmark(isSelected: isSelected)
                    }

                    Spacer(minLength: 0)

                    VStack(alignment: .trailing, spacing: PTLSpacing.xxs) {
                        if let ownershipSummary, ownershipSummary.isOwned {
                            PTLOwnershipBadge(
                                copiesCount: ownershipSummary.totalOwnedCopiesCount
                            )
                        }

                        if slot.hasMultipleVariants {
                            PTLVariantBadge(count: slot.variantsCount)
                        }
                    }
                }
                .padding(PTLCardGridLayout.badgeInset)
            }
            .overlay(alignment: .bottom) {
                PTLCardGridInfoOverlay {
                    VStack(alignment: .leading, spacing: PTLCardGridLayout.infoSpacing) {
                        // Reserved lines: constant overlay height,
                        // long names wrap instead of truncating.
                        Text(slot.representativeCard.name)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(appTheme.palette.textPrimary)
                            .lineLimit(PTLCardGridLayout.nameLineLimit, reservesSpace: true)

                        Text(metadataText)
                            .font(.caption2)
                            .foregroundStyle(appTheme.palette.textSecondary)
                            .lineLimit(PTLCardGridLayout.metadataLineLimit, reservesSpace: true)
                            .minimumScaleFactor(0.8)
                    }
                }
            }
            .ptlCardArtworkShadow(elevated: ownershipSummary?.isOwned == true)
    }

    private var metadataText: String {
        guard let ownershipSummary,
              ownershipSummary.isOwned
        else {
            return baseMetadataText
        }

        return "\(baseMetadataText) · \(ownershipSummary.ownedVariantsCount)/\(ownershipSummary.totalVariantsCount)"
    }

    private var baseMetadataText: String {
        if slot.hasMultipleVariants {
            return "\(slot.representativeCard.collectorNumber.full) · \(slot.variantsCount) varianti"
        }

        return slot.representativeCard.collectorNumber.full
    }
}

struct CardThumbnailImageView: View {
    @Environment(\.appTheme) private var appTheme
    private let card: CardSummary
    private let bucket: PTLImageDisplayBucket
    private let showsVerifiedFinish: Bool

    init(card: PokemonCard, bucket: PTLImageDisplayBucket = .thumbnail, showsVerifiedFinish: Bool = false) {
        self.init(card: CardSummary(card: card), bucket: bucket, showsVerifiedFinish: showsVerifiedFinish)
    }

    init(card: CardSummary, bucket: PTLImageDisplayBucket = .thumbnail, showsVerifiedFinish: Bool = false) {
        self.card = card
        self.bucket = bucket
        self.showsVerifiedFinish = showsVerifiedFinish
    }

    var body: some View {
        Group {
            if showsVerifiedFinish || bucket == .detail || bucket == .fullscreen || card.foil?.ballPattern != nil {
                VerifiedCardFinishFront(card: card, bucket: bucket, preferLive: showsVerifiedFinish) { image, images in
                    image.resizable().scaledToFit()
                        .overlay { StaticCardFinishPreview(images: images, bucket: bucket) }
                        .compositingGroup()
                } fallback: {
                    plainArtwork
                }
            } else {
                // Compact catalog browsing does not load masks for every card.
                plainArtwork
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: PTLCardGridLayout.artworkCornerRadius))
    }

    @ViewBuilder
    private var plainArtwork: some View {
        if !card.images.frontCandidates.isEmpty {
            CachedAsyncImage(urls: card.images.frontCandidates, bucket: bucket) { phase in
                if case let .success(image) = phase {
                    image.resizable().scaledToFit()
                } else {
                    placeholder
                }
            }
            .id(card.images.frontCandidates)
        } else {
            placeholder
        }
    }

    private var placeholder: some View {
        RoundedRectangle(cornerRadius: PTLCardGridLayout.artworkCornerRadius)
            .fill(appTheme.palette.accentSoft)
            .overlay {
                VStack(spacing: PTLSpacing.xs) {
                    Text(card.collectorNumber.numerator)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(appTheme.palette.accentText)

                    Image(systemName: "rectangle.stack")
                        .font(.title3)
                        .foregroundStyle(appTheme.palette.accentText)
                }
            }
    }
}

/// Keep the fallback scan until the precisely aligned Malie front is ready.
struct VerifiedCardFinishFront<Content: View, Fallback: View>: View {
    let card: CardSummary
    let bucket: PTLImageDisplayBucket
    var preferLive = false
    @ViewBuilder let content: (Image, CardImages) -> Content
    @ViewBuilder let fallback: () -> Fallback

    @State private var resolved: Resolution?

    private struct Resolution {
        let id: String
        let live: CardImages?
        let malie: CardImages?
    }

    private var useLive: Bool { preferLive || bucket == .detail || bucket == .fullscreen }

    var body: some View {
        Group {
            if let resolved, resolved.id == card.id {
                if let images = resolved.live, let front = images.front {
                    CachedAsyncImage(url: front, bucket: bucket) { phase in
                        switch phase {
                        case let .success(image):
                            content(image, images)
                        case .failure:
                            malieFallback(resolved.malie)
                        default:
                            fallback()
                        }
                    }
                    .id(front)
                } else {
                    malieFallback(resolved.malie)
                }
            } else {
                fallback()
            }
        }
        .task(id: card.id) {
            guard useLive || MalieFinishArtwork.isEligible(card) else { return }
            let live = useLive ? await TCGLiveMaterialArtwork.images(for: card) : nil
            let malie = await MalieFinishArtwork.images(for: card)
            guard !Task.isCancelled else { return }
            resolved = Resolution(id: card.id, live: live, malie: malie)
        }
    }

    @ViewBuilder private func malieFallback(_ images: CardImages?) -> some View {
        if let images, let front = images.front {
            CachedAsyncImage(url: front, bucket: bucket) { phase in
                if case let .success(image) = phase {
                    content(image, images)
                } else {
                    fallback()
                }
            }
            .id(front)
        } else {
            fallback()
        }
    }
}

/// One downsampled texture, with no animation, motion access or Metal in thumbnails.
struct StaticCardFinishPreview: View {
    let images: CardImages
    let bucket: PTLImageDisplayBucket

    var body: some View {
        if let url = images.etch ?? images.foil {
            CachedAsyncImage(url: url, bucket: bucket) { phase in
                if case let .success(image) = phase {
                    if images.etch != nil {
                        image.resizable().scaledToFit().blendMode(.softLight).opacity(images.opticalProfile == nil ? 0.35 : 0.16)
                    } else {
                        // Non-etched standard foils rely on the actual
                        // whiteplate for their visible pattern at rest.
                        let standardLive = ["FlatSilver", "SvHolo", "SwHolo"].contains(images.opticalProfile ?? "")
                        LinearGradient(
                            colors: [PTLColors.overlayText.opacity(standardLive ? 0.2 : 0),
                                     PTLColors.overlayText,
                                     PTLColors.overlayText.opacity(standardLive ? 0.2 : 0)],
                            startPoint: .bottomLeading, endPoint: .topTrailing
                        )
                        .mask { image.resizable().scaledToFit().luminanceToAlpha() }
                        .blendMode(.screen).opacity(standardLive ? 0.48 : 0.29)
                    }
                } else {
                    Color.clear
                }
            }
            .id(url)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

#Preview {
    let card = TestPreviewFactory.card()

    CollectionSlotThumbnailView(
        slot: CardCollectionSlot(
            identity: CollectionSlotIdentity(
                setCode: card.setCode,
                collectorNumber: card.collectorNumber.full,
                functionalCardID: card.identity.functionalCardID
            ),
            representativeCard: card,
            variants: [card, card]
        ),
        ownershipSummary: CardCollectionSlotOwnershipSummary(
            slotID: "preview",
            ownedVariantsCount: 1,
            totalVariantsCount: 2,
            totalOwnedCopiesCount: 3
        )
    )
    .frame(width: 120)
    .padding()
}
