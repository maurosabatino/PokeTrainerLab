import SwiftUI
import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem

struct CollectionSlotThumbnailView: View {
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
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            cardImageContainer

            VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                // Two reserved lines: every mosaic cell is the same
                // height and long names wrap instead of truncating.
                Text(slot.representativeCard.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PTLColors.primaryText)
                    .lineLimit(2, reservesSpace: true)

                Text(metadataText)
                    .font(.caption)
                    .foregroundStyle(PTLColors.secondaryText)
                    .lineLimit(1, reservesSpace: true)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, PTLSpacing.xxs)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
        ZStack {
            // No frame or mat around the card: the artwork sits
            // full-bleed on a layered 3D shadow, raised higher when
            // owned. Selection alone keeps an accent border (plus
            // the checkmark); a filled overlay hid the artwork.
            CardThumbnailImageView(card: slot.representativeCard)
                .aspectRatio(0.716, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: PTLCornerRadius.sm)
                            .strokeBorder(PTLColors.selectionBorder, lineWidth: 3)
                    }
                }
                .ptlCardArtworkShadow(elevated: ownershipSummary?.isOwned == true)

            VStack {
                HStack {
                    if isSelectionModeEnabled {
                        PTLSelectionCheckmark(isSelected: isSelected)
                    }

                    Spacer()
                }

                Spacer()

                HStack {
                    Spacer()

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
            }
            .padding(PTLSpacing.xs)
        }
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
    private let frontURL: URL?
    private let collectorNumber: String
    private let bucket: PTLImageDisplayBucket

    init(card: PokemonCard, bucket: PTLImageDisplayBucket = .thumbnail) {
        self.init(frontURL: card.images.front, collectorNumber: card.collectorNumber.numerator, bucket: bucket)
    }

    init(card: CardSummary) {
        self.init(frontURL: card.images.front, collectorNumber: card.collectorNumber.numerator, bucket: .thumbnail)
    }

    private init(frontURL: URL?, collectorNumber: String, bucket: PTLImageDisplayBucket) {
        self.frontURL = frontURL
        self.collectorNumber = collectorNumber
        self.bucket = bucket
    }

    var body: some View {
        Group {
            if let url = frontURL {
                CachedAsyncImage(url: url, bucket: bucket) { phase in
                    switch phase {
                    case .empty:
                        placeholder

                    case let .success(image):
                        image
                            .resizable()
                            .scaledToFit()

                    case .failure:
                        placeholder

                    @unknown default:
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: PTLCornerRadius.sm))
    }

    private var placeholder: some View {
        RoundedRectangle(cornerRadius: PTLCornerRadius.sm)
            .fill(PTLColors.cardSlotPlaceholderBackground)
            .overlay {
                VStack(spacing: PTLSpacing.xs) {
                    Text(collectorNumber)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(PTLColors.cardSlotPlaceholderText)

                    Image(systemName: "rectangle.stack")
                        .font(.title3)
                        .foregroundStyle(PTLColors.cardSlotPlaceholderText)
                }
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
