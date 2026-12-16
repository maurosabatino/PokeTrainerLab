extension L10n {
    enum InitialSync {
        static let emptyCatalogError = String(localized: "initial_sync.empty_catalog")
        static let retry = String(localized: "initial_sync.retry")
        static let continueWithPartial = String(localized: "initial_sync.continue_partial")

        static func partialSync(obtained: Int, expected: Int) -> String {
            String(format: String(localized: "initial_sync.partial_sync"), obtained, expected)
        }
    }
}
