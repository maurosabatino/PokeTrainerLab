import CoreGraphics
import Foundation

/// The Japanese publisher supplies 151/103 and 152/103 in one image.
/// Recognize only the two exact, internal references to that HTTPS asset.
/// A URL fragment does not turn other URLs into crop or file requests.
public enum PTLPublishedArtworkRegion: Sendable {
    case legendUpper
    case legendLower

    private static let legendSource =
        "https://www.30th.pokemon-card.com/images/m6a/cards/m6a_151152_49uhte7p.webp"

    public static func source(for candidate: URL) -> (url: URL, region: Self?) {
        let region: Self
        switch candidate.absoluteString {
        case legendSource + "#ptl-m6a-151": region = .legendUpper
        case legendSource + "#ptl-m6a-152": region = .legendLower
        default: return (candidate, nil)
        }
        guard let source = URL(string: legendSource) else { return (candidate, nil) }
        return (source, region)
    }

    var sourceSize: CGSize { CGSize(width: 800, height: 1146) }

    /// The long edge of a cropped half is the composite's width. Ask
    /// ImageIO for just enough composite pixels for the requested half.
    func compositePixelSize(for target: Int) -> Int {
        min(Int(sourceSize.height), Int(ceil(Double(target) * 1146.0 / 800.0)))
    }

    func crop(_ image: CGImage) -> CGImage? {
        guard image.height >= 2 else { return nil }
        let midpoint = image.height / 2
        let rect: CGRect
        switch self {
        case .legendUpper:
            rect = CGRect(x: 0, y: 0, width: image.width, height: midpoint)
        case .legendLower:
            rect = CGRect(x: 0, y: midpoint, width: image.width, height: image.height - midpoint)
        }
        return image.cropping(to: rect)
    }
}
