import Foundation

extension L10n {
    enum DeckShare {
        static let title = String(localized: "decks.share_qr.title")
        static let menu = String(localized: "decks.share_qr.menu")
        static let hint = String(localized: "decks.share_qr.hint")
        static let copyCode = String(localized: "decks.share_qr.copy_code")
        static let copied = String(localized: "decks.share_qr.copied")
        static let importTitle = String(localized: "decks.share_qr.import_title")
        static let scan = String(localized: "decks.share_qr.scan")
        static let pastePlaceholder = String(localized: "decks.share_qr.paste_placeholder")
        static let preview = String(localized: "decks.share_qr.preview")
        static let usePreview = String(localized: "decks.share_qr.use_preview")
        static let invalid = String(localized: "decks.share_qr.invalid")
        static let scannerUnavailable = String(localized: "decks.share_qr.scanner_unavailable")
        static let empty = String(localized: "decks.share_qr.empty")

        static func tooLarge(characters: Int, limit: Int) -> String {
            String(format: String(localized: "decks.share_qr.too_large"), Int64(characters), Int64(limit))
        }

        static func cardsCount(_ count: Int) -> String {
            String(format: String(localized: "decks.share_qr.cards_count"), Int64(count))
        }

        static func unsupportedVersion(_ version: Int) -> String {
            String(format: String(localized: "decks.share_qr.unsupported_version"), Int64(version))
        }
    }

    enum DeckPhotoImport {
        static let title = String(localized: "decks.photo_import.title")
        static let hint = String(localized: "decks.photo_import.hint")
        static let choose = String(localized: "decks.photo_import.choose")
        static let camera = String(localized: "decks.photo_import.camera")
        static let recognizing = String(localized: "decks.photo_import.recognizing")
        static let lines = String(localized: "decks.photo_import.lines")
        static let unrecognized = String(localized: "decks.photo_import.unrecognized")
        static let use = String(localized: "decks.photo_import.use")
        static let noText = String(localized: "decks.photo_import.no_text")
        static let failed = String(localized: "decks.photo_import.failed")
        static let cameraUnavailable = String(localized: "decks.photo_import.camera_unavailable")
    }
}
