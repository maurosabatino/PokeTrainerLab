import SwiftUI

/// Shimmer sweep for skeleton placeholders: the one loading animation
/// for content-shaped placeholders (see `PTLSkeletonCard`,
/// `PTLCardSkeletonGrid`, `PTLStateView` `.loading`). Full-screen or
/// section loading is always a shimmer skeleton, never a spinner;
/// determinate progress and small inline action progress are the only
/// `ProgressView` exceptions. With Reduce Motion (or `isActive` false)
/// the placeholder stays completely static: no overlay, no animation.
public struct PTLShimmer: ViewModifier {
    public let isActive: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = -1

    public init(isActive: Bool = true) {
        self.isActive = isActive
    }

    private var shouldAnimate: Bool {
        isActive && !reduceMotion
    }

    public func body(content: Content) -> some View {
        content
            .overlay {
                if shouldAnimate {
                    GeometryReader { proxy in
                        LinearGradient(
                            colors: [.clear, PTLColors.overlayText.opacity(0.18), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: max(proxy.size.width * 0.55, 1))
                        .offset(x: phase * proxy.size.width)
                    }
                    .allowsHitTesting(false)
                }
            }
            .clipped()
            .task(id: shouldAnimate) {
                phase = -1
                guard shouldAnimate else { return }
                withAnimation(.linear(duration: 1.4).repeatForever(autoreverses: false)) {
                    phase = 1
                }
            }
    }
}

public extension View {
    /// Applies the skeleton shimmer sweep; static under Reduce Motion.
    func ptlShimmer(isActive: Bool = true) -> some View {
        modifier(PTLShimmer(isActive: isActive))
    }
}

#Preview {
    VStack(spacing: PTLSpacing.md) {
        RoundedRectangle(cornerRadius: PTLCornerRadius.md)
            .fill(AppTheme.oceano.palette.surfaceMuted)
            .frame(height: 80)
            .ptlShimmer()
        RoundedRectangle(cornerRadius: PTLCornerRadius.md)
            .fill(AppTheme.oceano.palette.surfaceMuted)
            .frame(height: 80)
            .ptlShimmer(isActive: false)
    }
    .padding()
}
