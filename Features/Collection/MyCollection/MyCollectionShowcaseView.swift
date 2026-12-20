import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem
import SwiftUI

struct MyCollectionShowcaseView<CardDestination: View, SetDestination: View>: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let featured: MyCollectionEntry
    let recent: [MyCollectionEntry]
    let featuredProgress: MyCollectionShowcase.SetProgress?
    let nearComplete: [MyCollectionShowcase.SetProgress]
    let cardDestination: (MyCollectionEntry) -> CardDestination
    let setDestination: (CardSet) -> SetDestination

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.lg) {
            NavigationLink {
                cardDestination(featured)
            } label: {
                hero
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)

            if !recent.isEmpty { recentStrip }
            if !nearComplete.isEmpty { progressSection }
        }
    }

    private var hero: some View {
        let shape = RoundedRectangle(cornerRadius: theme.cornerRadius)
        let columns = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PTLSpacing.md))
            : AnyLayout(HStackLayout(alignment: .center, spacing: PTLSpacing.sm))

        return columns {
            VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                Label(L10n.MyCollection.featured, systemImage: "sparkle")
                    .font(PTLTypography.overline)
                    .foregroundStyle(theme.palette.accentText)
                Text(verbatim: featured.summary.name)
                    .font(PTLTypography.title)
                    .foregroundStyle(theme.palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if let featuredProgress {
                    Text(verbatim: featuredProgress.set.name)
                        .font(PTLTypography.caption)
                        .foregroundStyle(theme.palette.textSecondary)
                    Text(L10n.MyCollection.setProgress(owned: featuredProgress.owned, total: featuredProgress.total))
                        .font(PTLTypography.captionSemibold)
                        .monospacedDigit()
                        .foregroundStyle(theme.palette.accentText)
                } else {
                    Text(verbatim: setLine(featured))
                        .font(PTLTypography.caption)
                        .foregroundStyle(theme.palette.textSecondary)
                }
                Image(systemName: "arrow.up.right")
                    .font(PTLTypography.captionSemibold)
                    .foregroundStyle(theme.palette.accentText)
                    .padding(PTLSpacing.sm)
                    .background(theme.palette.accentSoft, in: Circle())
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            artwork(featured, bucket: .detail)
                .frame(minWidth: 105, idealWidth: 135, maxWidth: 155)
                .overlay {
                    RoundedRectangle(cornerRadius: PTLCornerRadius.sm)
                        .strokeBorder(theme.palette.accent.opacity(0.65), lineWidth: 1)
                }
                .rotationEffect(.degrees(dynamicTypeSize.isAccessibilitySize ? 0 : 7))
                .ptlCardArtworkShadow()
                .padding(PTLSpacing.sm)
        }
        .padding(PTLSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            shape.fill(theme.palette.surface)
            shape.fill(
                RadialGradient(
                    colors: [theme.palette.accent.opacity(0.38), theme.palette.accent.opacity(0)],
                    center: .trailing,
                    startRadius: 16,
                    endRadius: 290
                )
            )
        }
        .overlay {
            shape.strokeBorder(theme.palette.accent.opacity(0.25), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .contentShape(shape)
    }

    private var recentStrip: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            sectionTitle(L10n.MyCollection.recentAdditions)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: PTLSpacing.sm) {
                    ForEach(recent) { entry in
                        NavigationLink {
                            cardDestination(entry)
                        } label: {
                            VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                                artwork(entry, bucket: .thumbnail)
                                Text(verbatim: entry.summary.name)
                                    .font(PTLTypography.captionSemibold)
                                    .foregroundStyle(theme.palette.textPrimary)
                                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                                Text(verbatim: setLine(entry))
                                    .font(PTLTypography.caption)
                                    .foregroundStyle(theme.palette.textSecondary)
                                    .lineLimit(1)
                            }
                            .frame(width: dynamicTypeSize.isAccessibilitySize ? 176 : 120, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private var progressSection: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            sectionTitle(L10n.MyCollection.nearComplete)
            PTLCardContainer {
                VStack(spacing: PTLSpacing.sm) {
                    ForEach(nearComplete) { progress in
                        NavigationLink {
                            setDestination(progress.set)
                        } label: {
                            progressRow(progress)
                        }
                        .buttonStyle(.plain)
                        if progress.id != nearComplete.last?.id { Divider() }
                    }
                }
            }
        }
    }

    private func progressRow(_ progress: MyCollectionShowcase.SetProgress) -> some View {
        HStack(spacing: PTLSpacing.sm) {
            VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                Text(verbatim: progress.set.name)
                    .font(PTLTypography.subheadlineSemibold)
                    .foregroundStyle(theme.palette.textPrimary)
                Text(L10n.MyCollection.setProgress(owned: progress.owned, total: progress.total))
                    .font(PTLTypography.caption)
                    .monospacedDigit()
                    .foregroundStyle(theme.palette.textSecondary)
                ProgressView(value: progress.fraction)
                    .tint(theme.palette.accent)
                    .accessibilityHidden(true)
            }
            Image(systemName: "chevron.forward")
                .font(PTLTypography.captionSemibold)
                .foregroundStyle(theme.palette.textSecondary)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(PTLTypography.title3)
            .foregroundStyle(theme.palette.textPrimary)
            .accessibilityAddTraits(.isHeader)
    }

    private func setLine(_ entry: MyCollectionEntry) -> String {
        let summary = entry.summary
        let code = summary.setAbbreviation.isEmpty ? summary.setCode.uppercased() : summary.setAbbreviation
        return "\(code) · \(summary.collectorNumber.full)"
    }

    private func artwork(_ entry: MyCollectionEntry, bucket: PTLImageDisplayBucket) -> some View {
        let shape = RoundedRectangle(cornerRadius: PTLCornerRadius.sm)
        return shape.fill(theme.palette.surfaceMuted)
            .aspectRatio(0.716, contentMode: .fit)
            .overlay {
                if let url = entry.summary.images.front {
                    CachedAsyncImage(url: url, bucket: bucket) { phase in
                        if case let .success(image) = phase {
                            image.resizable().scaledToFit()
                        } else {
                            artworkPlaceholder
                        }
                    }
                } else {
                    artworkPlaceholder
                }
            }
            .clipShape(shape)
            .accessibilityHidden(true)
    }

    private var artworkPlaceholder: some View {
        Image(systemName: "rectangle.stack")
            .font(PTLTypography.title3)
            .foregroundStyle(theme.palette.accentText)
    }
}
