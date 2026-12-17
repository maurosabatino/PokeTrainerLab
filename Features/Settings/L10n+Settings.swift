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

            static func partialSync(obtained: Int, expected: Int) -> String {
                String(
                    format: String(localized: "settings.profile.language.partial_sync"),
                    obtained, expected
                )
            }
        }

        enum Backup {
            static let sectionTitle = String(localized: "settings.backup.section.title")
            static let footer = String(localized: "settings.backup.footer")
            static let exportCollection = String(localized: "settings.backup.export_collection")
            static let shareCollection = String(localized: "settings.backup.share_collection")
            static let exportBackup = String(localized: "settings.backup.export_backup")
            static let shareBackup = String(localized: "settings.backup.share_backup")
            static let restore = String(localized: "settings.backup.restore")
            static let collectionExported = String(localized: "settings.backup.collection_exported")
            static let backupExported = String(localized: "settings.backup.backup_exported")
            static let operationError = String(localized: "settings.backup.operation_error")
            static let restoreError = String(localized: "settings.backup.restore_error")

            static func collectionExportedSkipping(_ count: Int) -> String {
                String(format: String(localized: "settings.backup.collection_exported_skipping"), count)
            }

            static func restoreCompleted(_ deckCount: Int) -> String {
                String(format: String(localized: "settings.backup.restore_completed"), deckCount)
            }
        }

        enum CloudSync {
            static let sectionTitle = String(localized: "settings.icloud.section_title")
            static let toggle = String(localized: "settings.icloud.toggle")
            static let footer = String(localized: "settings.icloud.footer")
            static let syncNow = String(localized: "settings.icloud.sync_now")
            static let statusOff = String(localized: "settings.icloud.status.off")
            static let statusNeverSynced = String(localized: "settings.icloud.status.never_synced")
            static let statusSyncing = String(localized: "settings.icloud.status.syncing")
            static let unavailableNoAccount = String(localized: "settings.icloud.unavailable.no_account")
            static let unavailableRestricted = String(localized: "settings.icloud.unavailable.restricted")
            static let unavailableContainer = String(localized: "settings.icloud.unavailable.container")
            static let unavailableUnknown = String(localized: "settings.icloud.unavailable.unknown")

            static func statusLastSync(_ date: String) -> String {
                String(format: String(localized: "settings.icloud.status.last_sync"), date)
            }

            static func statusFailed(_ message: String) -> String {
                String(format: String(localized: "settings.icloud.status.failed"), message)
            }
        }

        enum Notifications {
            static let sectionTitle = String(localized: "settings.notifications.section_title")
            static let rotationToggle = String(localized: "settings.notifications.rotation_toggle")
            static let rotationFooter = String(localized: "settings.notifications.rotation_footer")
            static let rotationTitle = String(localized: "settings.notifications.rotation_title")
            static let evaluationError = String(localized: "settings.notifications.evaluation_error")

            static func rotationBody(cards: Int, decks: Int) -> String {
                String(
                    format: String(localized: "settings.notifications.rotation_body"),
                    Int64(cards), Int64(decks)
                )
            }

            static func rotationStatus(_ count: Int) -> String {
                String(
                    format: String(localized: "settings.notifications.rotation_status"),
                    Int64(count)
                )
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
            static let imageCacheSizeLabel = String(localized: "settings.debug.image_cache_size.label")
            static let clearImageCacheButton = String(localized: "settings.debug.clear_image_cache.button")
            static let clearImageCacheDialogTitle = String(localized: "settings.debug.clear_image_cache.dialog.title")
            static let clearImageCacheDialogButton = String(localized: "settings.debug.clear_image_cache.dialog.button")
            static let clearImageCacheDialogMessage = String(localized: "settings.debug.clear_image_cache.dialog.message")
            static let resetDatabaseButton = String(localized: "settings.debug.reset_database.button")
            static let resetDatabaseDialogTitle = String(localized: "settings.debug.reset_database.dialog.title")
            static let resetDatabaseDialogButton = String(localized: "settings.debug.reset_database.dialog.button")
            static let resetDatabaseDialogMessage = String(localized: "settings.debug.reset_database.dialog.message")

            static func clearImageCacheError(_ message: String) -> String {
                String(format: String(localized: "settings.debug.clear_image_cache.error"), message)
            }
        }
    }
}
