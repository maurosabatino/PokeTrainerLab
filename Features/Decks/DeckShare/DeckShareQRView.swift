import CoreImage.CIFilterBuiltins
import PokeTrainerLabDomain
import SwiftUI
import UIKit
import PokeTrainerLabDesignSystem

/// Shows the deck as a QR code when the compressed payload honestly fits
/// one; oversized decks get the copyable code and an explicit explanation
/// instead of an unscannable dense QR.
struct DeckShareQRView: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    let deck: Deck
    let cardsByVariantID: [String: PokemonCard]

    private var encoded: Result<DeckShareEncoded, DeckShareCodecError> {
        let codec = DeckShareCodecUseCase()
        do {
            return .success(try codec.encode(codec.payload(deck: deck, cardsByVariantID: cardsByVariantID)))
        } catch let error as DeckShareCodecError {
            return .failure(error)
        } catch {
            return .failure(.compressionFailed)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: PTLSpacing.lg) {
                Text(deck.name)
                    .font(.headline)
                switch encoded {
                case .success(let share):
                    if share.fitsQRCode, let image = Self.qrImage(for: share.text) {
                        Image(uiImage: image)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 280, maxHeight: 280)
                            .accessibilityLabel(L10n.DeckShare.title)
                        Text(L10n.DeckShare.hint)
                            .font(.footnote)
                            .foregroundStyle(appTheme.palette.textSecondary)
                            .multilineTextAlignment(.center)
                    } else {
                        Label(
                            L10n.DeckShare.tooLarge(
                                characters: share.characterCount,
                                limit: DeckSharePayload.qrCharacterLimit
                            ),
                            systemImage: "exclamationmark.triangle"
                        )
                        .font(.footnote)
                        .foregroundStyle(appTheme.palette.warning)
                    }
                    Button {
                        UIPasteboard.general.string = share.text
                        copied = true
                    } label: {
                        Label(copied ? L10n.DeckShare.copied : L10n.DeckShare.copyCode, systemImage: "doc.on.doc")
                    }
                    .buttonStyle(.bordered)
                case .failure:
                    PTLStateView(PTLStateContent(kind: .empty, title: L10n.DeckShare.empty, systemImage: "qrcode"))
                }
                Spacer()
            }
            .padding()
            .navigationTitle(L10n.DeckShare.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.Common.done) { dismiss() }
                }
            }
        }
    }

    /// CoreImage QR generation; medium correction matches the payload
    /// budget declared in `DeckSharePayload.qrCharacterLimit`.
    static func qrImage(for text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        guard let cgImage = CIContext().createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
