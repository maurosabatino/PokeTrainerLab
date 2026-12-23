import SwiftUI
import PokeTrainerLabDesignSystem

/// Resolve the same image candidates as the card, with a small decode.
/// The result is cached in view state per artwork, independent of tilt.
struct CardArtworkBackdrop: View {
    let candidates: [URL]
    @Environment(\.ptlImagePipeline) private var pipeline
    @State private var palette: PTLArtworkPalette?

    var body: some View {
        ZStack {
            PTLColors.fullscreenBackground
            if let palette {
                LinearGradient(colors: [color(palette.top), color(palette.bottom), .black],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [color(palette.bottom).opacity(0.6), .clear],
                               center: .center, startRadius: 16, endRadius: 360)
            } else {
                RadialGradient(colors: [PTLColors.overlayText.opacity(0.12), .clear],
                               center: .center, startRadius: 8, endRadius: 410)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
        .task(id: candidates) {
            palette = nil
            guard !candidates.isEmpty else { return }
            do {
                let image = try await pipeline.image(for: PTLImageRequest(candidates: candidates, bucket: .rowThumbnail))
                guard let cgImage = image.cgImage, !Task.isCancelled else { return }
                let result = await Task.detached(priority: .utility) { PTLArtworkPalette.sample(cgImage) }.value
                guard !Task.isCancelled else { return }
                palette = result
            } catch { /* Missing artwork keeps the neutral background. */ }
        }
    }

    private func color(_ rgb: PTLArtworkPalette.RGB) -> Color {
        Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}
