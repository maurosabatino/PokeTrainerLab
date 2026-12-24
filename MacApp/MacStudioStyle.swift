import SwiftUI
import PokeTrainerLabDomain

/// The gallery is opaque and quiet; glass is reserved for navigation and controls.
struct MacStudioStage: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme

    var body: some View {
        LinearGradient(
            colors: [Color(nsColor: .windowBackgroundColor),
                     colorScheme == .dark ? Color(nsColor: .underPageBackgroundColor)
                         : theme.palette.background.opacity(0.75)],
            startPoint: .top, endPoint: .bottom
        )
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

struct MacStudioPanel: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .background(Color.primary.opacity(colorScheme == .dark ? 0.045 : 0.025),
                        in: RoundedRectangle(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(.primary.opacity(0.07))
            }
    }
}

/// A real button, with one full-row hit target and no selectable group tag.
struct MacSidebarDisclosure: View {
    let title: String
    var icon: String?
    @Binding var expanded: Bool
    let indent: CGFloat
    let identifier: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) {
                expanded.toggle()
            }
        } label: {
            HStack(spacing: 7) {
                if let icon {
                    Image(systemName: icon).frame(width: 16)
                }
                Text(title)
                    .fontWeight(indent == 0 ? .medium : .regular)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .rotationEffect(.degrees(expanded ? 90 : 0))
                    .foregroundStyle(.secondary)
            }
            .padding(.leading, indent * 14)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(expanded ? "Espanso" : "Compresso")
        .accessibilityHint("Espandi o comprimi il gruppo")
        .accessibilityIdentifier("mac.sidebar.group.\(identifier)")
    }
}

struct MacStudioMetric: View {
    let title: String
    let value: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(value.formatted()).font(.title3.weight(.semibold)).monospacedDigit()
        }
    }
}

struct MacStudioProgressRing: View {
    let owned: Int
    let total: Int

    private var fraction: Double { min(1, max(0, Double(owned) / Double(max(1, total)))) }

    var body: some View {
        ZStack {
            Circle().stroke(.quaternary, lineWidth: 5)
            Circle().trim(from: 0, to: fraction)
                .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(fraction, format: .percent.precision(.fractionLength(0)))
                .font(.caption.weight(.semibold)).monospacedDigit()
        }
        .frame(width: 55, height: 55)
        .accessibilityLabel("Completamento set")
        .accessibilityValue(fraction.formatted(.percent.precision(.fractionLength(0))))
    }
}

/// No tile chrome except for active selection/hover; retain exact printing identity.
struct MacStudioCardTile: View {
    let card: CardSummary
    let copies: Int
    let selected: Bool
    let dimmed: Bool
    @State private var hovering = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            MacCardThumbnail(card: card)
                .saturation(dimmed ? 0 : 1)
                .opacity(dimmed ? 0.55 : 1)
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.35 : 0.18), radius: 5, y: 3)
                .padding(3)
                .overlay {
                    RoundedRectangle(cornerRadius: 11)
                        .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2)
                }
            Text(card.name)
                .font(.subheadline.weight(.medium)).lineLimit(1)
            HStack(spacing: 4) {
                Text("\(card.setAbbreviation) \(card.collectorNumber.full)")
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 0)
                if copies > 0 {
                    Text("×\(copies)")
                        .font(.caption2.weight(.semibold)).monospacedDigit()
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .background(Color.accentColor.opacity(0.16), in: Capsule())
                }
            }
        }
        .padding(6)
        .background(selected ? Color.accentColor.opacity(0.08) :
                        Color.primary.opacity(hovering ? 0.04 : 0), in: RoundedRectangle(cornerRadius: 12))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .accessibilityLabel(card.name)
        .accessibilityValue("\(card.setAbbreviation) \(card.collectorNumber.full), \(copies) copie")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
