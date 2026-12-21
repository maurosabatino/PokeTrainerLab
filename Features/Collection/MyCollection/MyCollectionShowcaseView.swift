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
        VStack(alignment: .leading, spacing: PTLSpacing.section) {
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

    @ViewBuilder
    private var hero: some View {
        if let url = featured.summary.images.front {
            // Use one decoded image for both the card and the backdrop.
            CachedAsyncImage(url: url, bucket: .detail) { phase in
                if case let .success(image) = phase {
                    heroComposition(image: image)
                } else {
                    heroComposition(image: nil)
                }
            }
        } else {
            heroComposition(image: nil)
        }
    }

    private func heroComposition(image: Image?) -> some View {
        let shape = RoundedRectangle(cornerRadius: theme.cornerRadius)
        let columns = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PTLSpacing.md))
            : AnyLayout(HStackLayout(alignment: .center, spacing: PTLSpacing.sm))

        return columns {
            heroCaption
                .frame(minWidth: 106, maxWidth: .infinity, alignment: .leading)
            heroCard(image: image)
                .frame(width: dynamicTypeSize.isAccessibilitySize ? 152 : 174)
                .rotationEffect(.degrees(dynamicTypeSize.isAccessibilitySize ? 0 : -8))
                .offset(x: dynamicTypeSize.isAccessibilitySize ? 0 : PTLSpacing.xs)
        }
        .padding(.leading, PTLSpacing.md)
        .padding(.trailing, PTLSpacing.md)
        .padding(.vertical, PTLSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            heroBackdrop(image: image)
                .clipShape(shape)
        }
        .contentShape(shape)
    }

    private var heroCaption: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            HStack(spacing: PTLSpacing.xs) {
                Label(L10n.MyCollection.featured, systemImage: "sparkle")
                Image(systemName: "arrow.up.right")
                    .accessibilityHidden(true)
            }
            .font(PTLTypography.overline)
            .foregroundStyle(theme.palette.accentText)

            // Treat the suffix as part of the name instead of leaving
            // “ex” by itself after a line break.
            Text(verbatim: featured.summary.name.replacingOccurrences(of: "-ex", with: "‑ex"))
                .font(PTLTypography.title)
                .foregroundStyle(theme.palette.textPrimary)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.72)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(Text(verbatim: featured.summary.name))
                .accessibilityAddTraits(.isHeader)

            if let featuredProgress {
                Text(verbatim: featuredProgress.set.name)
                    .font(PTLTypography.caption)
                    .foregroundStyle(theme.palette.textSecondary)
                Text(verbatim: "\(featuredProgress.owned.formatted()) / \(featuredProgress.total.formatted())")
                    .font(PTLTypography.metricSmall)
                    .foregroundStyle(theme.palette.accentText)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .accessibilityLabel(
                        L10n.MyCollection.setProgress(owned: featuredProgress.owned, total: featuredProgress.total)
                    )
            } else {
                Text(verbatim: setLine(featured))
                    .font(PTLTypography.caption)
                    .foregroundStyle(theme.palette.textSecondary)
            }
        }
        .padding(.vertical, PTLSpacing.xs)
    }

    private func heroCard(image: Image?) -> some View {
        let shape = RoundedRectangle(cornerRadius: PTLCornerRadius.sm)
        return shape.fill(theme.palette.surfaceMuted)
            .aspectRatio(0.716, contentMode: .fit)
            .overlay {
                if let image {
                    image.resizable().scaledToFit()
                } else {
                    artworkPlaceholder
                }
            }
            .clipShape(shape)
            .ptlCardArtworkShadow(elevated: true)
            .accessibilityHidden(true)
    }

    private func heroBackdrop(image: Image?) -> some View {
        GeometryReader { proxy in
            ZStack {
                theme.palette.surface
                if let image {
                    image
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topTrailing)
                        .clipped()
                        .blur(radius: 16)
                        .opacity(0.67)
                } else {
                    RadialGradient(
                        colors: [theme.palette.accent.opacity(0.33), theme.palette.accent.opacity(0)],
                        center: .trailing,
                        startRadius: 16,
                        endRadius: 270
                    )
                }
                LinearGradient(
                    stops: [
                        .init(color: theme.palette.surface, location: 0),
                        .init(color: theme.palette.surface.opacity(0.93), location: 0.38),
                        .init(color: theme.palette.surface.opacity(0.65), location: 0.56),
                        .init(color: theme.palette.surface.opacity(0.14), location: 1)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            }
            .clipped()
        }
        .accessibilityHidden(true)
    }

    private var recentStrip: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            sectionTitle(L10n.MyCollection.recentAdditions)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: PTLSpacing.md) {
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
            VStack(spacing: PTLSpacing.xs) {
                ForEach(nearComplete) { progress in
                    NavigationLink {
                        setDestination(progress.set)
                    } label: {
                        progressRow(progress)
                    }
                    .buttonStyle(.plain)
                    if progress.id != nearComplete.last?.id {
                        Divider().overlay(theme.palette.border)
                    }
                }
            }
        }
    }

    private func progressRow(_ progress: MyCollectionShowcase.SetProgress) -> some View {
        HStack(spacing: PTLSpacing.sm) {
            if !dynamicTypeSize.isAccessibilitySize {
                SetBrandingView(cardSet: progress.set)
                    .frame(width: 46, height: 35)
                    .padding(PTLSpacing.xxs)
                    .background(theme.palette.accentSoft, in: RoundedRectangle(cornerRadius: PTLCornerRadius.sm))
                    .accessibilityHidden(true)
            }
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
        .frame(minHeight: 48)
        .padding(.vertical, PTLSpacing.xxs)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.title3.weight(.semibold))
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
