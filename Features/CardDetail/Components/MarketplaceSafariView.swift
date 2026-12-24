import PokeTrainerLabDomain
import SafariServices
import SwiftUI

/// One external marketplace link chosen for in-app presentation.
struct MarketplaceLinkItem: Identifiable {
    let marketplace: MarketplaceSearch
    let url: URL

    var id: String { marketplace.rawValue }
}

/// In-app browser for marketplace links, when the user prefers
/// in-app opening over the system browser in Settings > Prezzi.
/// Plain `SFSafariViewController`: the marketplace page renders
/// itself, with Safari's own chrome and privacy protections.
struct MarketplaceSafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }

    func updateUIViewController(
        _ uiViewController: SFSafariViewController, context: Context
    ) {}
}
