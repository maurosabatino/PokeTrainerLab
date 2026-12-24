import Foundation

struct ExpansionBinderPagination: Equatable {
    let count: Int
    let pockets: Int
    let skipFirstPage: Bool

    init(count: Int, pockets: Int, skipFirstPage: Bool) {
        self.count = max(0, count)
        self.pockets = max(1, pockets)
        self.skipFirstPage = skipFirstPage
    }

    private var cover: Int { skipFirstPage ? 1 : 0 }

    var pageCount: Int {
        max(1, count / pockets + (count % pockets == 0 ? 0 : 1) + cover)
    }

    func clamp(_ page: Int) -> Int { min(max(0, page), pageCount - 1) }

    func slotIndex(page: Int, pocket: Int) -> Int? {
        let logicalPage = clamp(page) - cover
        guard logicalPage >= 0, (0 ..< pockets).contains(pocket) else { return nil }
        let index = logicalPage * pockets + pocket
        return index < count ? index : nil
    }

    func page(containing slotIndex: Int) -> Int {
        clamp(max(0, slotIndex) / pockets + cover)
    }

    func preservingAnchor(from old: ExpansionBinderPagination, page: Int) -> Int {
        if let first = old.slotIndex(page: page, pocket: 0) {
            return self.page(containing: min(first, count - 1))
        }
        return clamp(page)
    }

    /// Keep alphabetic prefixes/suffixes intact and normalize every digit run,
    /// so 001, 1, TG01, tg1 and 007a are all usable without guessing a card.
    static func normalizedNumber(_ raw: String) -> String {
        let compact = raw.uppercased().filter { !$0.isWhitespace && $0 != "#" }
        return compact.replacingOccurrences(
            of: "(?<![0-9])0+(?=[0-9])", with: "", options: .regularExpression
        )
    }
}
