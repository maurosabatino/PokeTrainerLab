extension L10n {
    enum Settings {
        static let title = String(localized: "settings.title")

        enum Profile {
            static let sectionTitle = String(localized: "settings.profile.section.title")
            static let cardLanguageLabel = String(localized: "settings.profile.card_language.label")
            static let competitiveFormatLabel = String(localized: "settings.profile.competitive_format.label")
            static let appLanguageLabel = String(localized: "settings.profile.app_language.label")
            static let appLanguageNote = String(localized: "settings.profile.app_language.note")
            static let downloadConfirmButtonConfirm = String(localized: "settings.profile.card_language.download_confirm.button.confirm")
            static let downloadConfirmButtonCancel = String(localized: "settings.profile.card_language.download_confirm.button.cancel")
            static let downloading = String(localized: "settings.profile.language.downloading")

            static func downloadConfirmTitle(_ lang: String) -> String {
                String(format: String(localized: "settings.profile.card_language.download_confirm.title"), lang)
            }

            static func downloadConfirmMessage(_ lang: String) -> String {
                String(format: String(localized: "settings.profile.card_language.download_confirm.message"), lang)
            }

            static func progress(completed: Int, total: Int) -> String {
                String(format: String(localized: "settings.profile.language.progress"), completed, total)
            }

            static func downloadError(_ message: String) -> String {
                String(format: String(localized: "settings.profile.language.error"), message)
            }
        }

        enum Database {
            static let sectionTitle = String(localized: "settings.database.section.title")
            static let updateButton = String(localized: "settings.database.update.button")
            static let versionLabel = String(localized: "settings.database.version.label")
            static let alreadyUpdatedTitle = String(localized: "settings.database.already_updated.alert.title")
            static let alreadyUpdatedMessage = String(localized: "settings.database.already_updated.alert.message")
        }

        enum Debug {
            static let sectionTitle = String(localized: "settings.debug.section.title")
            static let imageCacheLabel = String(localized: "settings.debug.image_cache.label")
            static let clearImageCacheButton = String(localized: "settings.debug.clear_image_cache.button")
            static let clearImageCacheDialogTitle = String(localized: "settings.debug.clear_image_cache.dialog.title")
            static let clearImageCacheDialogButton = String(localized: "settings.debug.clear_image_cache.dialog.button")
            static let clearImageCacheDialogMessage = String(localized: "settings.debug.clear_image_cache.dialog.message")
            static let resetDatabaseButton = String(localized: "settings.debug.reset_database.button")
            static let resetDatabaseDialogTitle = String(localized: "settings.debug.reset_database.dialog.title")
            static let resetDatabaseDialogButton = String(localized: "settings.debug.reset_database.dialog.button")
            static let resetDatabaseDialogMessage = String(localized: "settings.debug.reset_database.dialog.message")
        }
    }
}
