import PokeTrainerLabDomain

extension L10n {
    enum Settings {
        static let title = String(localized: "settings.title")

        enum Marketplace {
            static let sectionTitle = String(
                localized: "settings.marketplace.section_title"
            )
            static let footer = String(localized: "settings.marketplace.footer")
            static let primary = String(localized: "settings.marketplace.primary")
            static let catalogLabel = String(
                localized: "settings.marketplace.catalog_label"
            )
            static let linkOpeningLabel = String(
                localized: "settings.marketplace.link_opening_label"
            )
            static let minimumConditionLabel = String(
                localized: "settings.marketplace.minimum_condition_label"
            )
            static let languagesLabel = String(
                localized: "settings.marketplace.languages_label"
            )

            static func toggleTitle(_ marketplace: MarketplaceSearch) -> String {
                switch marketplace {
                case .cardTrader:
                    String(localized: "settings.marketplace.cardtrader_toggle")
                case .cardmarket:
                    String(localized: "settings.marketplace.cardmarket_toggle")
                }
            }

            static func catalogTitle(_ catalog: MarketplaceCatalog) -> String {
                switch catalog {
                case .international:
                    String(localized: "settings.marketplace.catalog.international")
                case .japanese:
                    String(localized: "settings.marketplace.catalog.japanese")
                }
            }

            static func linkOpeningTitle(
                _ opening: MarketplaceLinkOpening
            ) -> String {
                switch opening {
                case .inApp:
                    String(localized: "settings.marketplace.link_opening.in_app")
                case .browser:
                    String(localized: "settings.marketplace.link_opening.browser")
                }
            }

            static func conditionTitle(
                _ condition: MarketplaceMinimumCondition
            ) -> String {
                switch condition {
                case .any:
                    String(localized: "settings.marketplace.condition.any")
                case .nearMintOrBetter:
                    String(localized: "settings.marketplace.condition.near_mint")
                case .mintOnly:
                    String(localized: "settings.marketplace.condition.mint")
                }
            }
        }

        enum Profile {
            static let sectionTitle = String(localized: "settings.profile.section.title")
            static let displayNameLabel = String(localized: "settings.profile.display_name.label")
            static let displayNamePlaceholder = String(localized: "settings.profile.display_name.placeholder")
            static let cardLanguageLabel = String(localized: "settings.profile.card_language.label")
            static let competitiveFormatLabel = String(localized: "settings.profile.competitive_format.label")
            static let appLanguageLabel = String(localized: "settings.profile.app_language.label")
            static let appLanguageNote = String(localized: "settings.profile.app_language.note")
            static let downloadConfirmButtonConfirm = String(localized: "settings.profile.card_language.download_confirm.button.confirm")
            static let downloadConfirmButtonCancel = String(localized: "settings.profile.card_language.download_confirm.button.cancel")
            static let downloading = String(localized: "settings.profile.language.downloading")

            // Play! Pokémon identity for the official deck list form.
            static let playSectionTitle = String(localized: "settings.profile.play_section.title")
            static let firstNameLabel = String(localized: "settings.profile.first_name.label")
            static let lastNameLabel = String(localized: "settings.profile.last_name.label")
            static let playerIDLabel = String(localized: "settings.profile.player_id.label")
            static let dateOfBirthLabel = String(localized: "settings.profile.date_of_birth.label")
            static let ageDivisionLabel = String(localized: "settings.profile.age_division.label")
            static let divisionAuto = String(localized: "settings.profile.division_auto")
            static let playNote = String(localized: "settings.profile.play_note")

            static func divisionComputed(_ division: String) -> String {
                String(
                    format: String(localized: "settings.profile.division_computed"),
                    division
                )
            }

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

        enum BanList {
            static let sectionTitle = String(localized: "settings.banlist.section_title")
            static let footer = String(localized: "settings.banlist.footer")
            static let importButton = String(localized: "settings.banlist.import_button")
            static let replaceButton = String(localized: "settings.banlist.replace_button")
            static let removeButton = String(localized: "settings.banlist.remove_button")
            static let removeConfirmTitle = String(localized: "settings.banlist.remove_confirm.title")
            static let removeConfirmMessage = String(localized: "settings.banlist.remove_confirm.message")
            static let statusLabel = String(localized: "settings.banlist.status.label")
            static let statusNone = String(localized: "settings.banlist.status.none")
            static let sourceLabel = String(localized: "settings.banlist.source.label")
            static let updatedLabel = String(localized: "settings.banlist.updated.label")
            static let importedLabel = String(localized: "settings.banlist.imported.label")
            static let removedOK = String(localized: "settings.banlist.removed_ok")

            static func statusImported(standard: Int, expanded: Int) -> String {
                String(
                    format: String(localized: "settings.banlist.status.imported"),
                    Int64(standard), Int64(expanded)
                )
            }

            static func importedOK(_ count: Int) -> String {
                String(format: String(localized: "settings.banlist.imported_ok"), Int64(count))
            }

            static func readFailed(_ message: String) -> String {
                String(format: String(localized: "settings.banlist.read_failed"), message)
            }

            enum Error {
                static let emptyFile = String(localized: "settings.banlist.error.empty_file")
                static let invalidJSON = String(localized: "settings.banlist.error.invalid_json")
                static let rootNotObject = String(localized: "settings.banlist.error.root_not_object")
                static let emptyList = String(localized: "settings.banlist.error.empty_list")

                static func fileTooLarge(_ limitKB: Int) -> String {
                    String(
                        format: String(localized: "settings.banlist.error.file_too_large"),
                        Int64(limitKB)
                    )
                }

                static func unknownField(_ field: String) -> String {
                    String(format: String(localized: "settings.banlist.error.unknown_field"), field)
                }

                static func missingField(_ field: String) -> String {
                    String(format: String(localized: "settings.banlist.error.missing_field"), field)
                }

                static func invalidFieldType(_ field: String) -> String {
                    String(
                        format: String(localized: "settings.banlist.error.invalid_field_type"),
                        field
                    )
                }

                static func unsupportedVersion(_ version: Int) -> String {
                    String(
                        format: String(localized: "settings.banlist.error.unsupported_version"),
                        Int64(version)
                    )
                }

                static func invalidUpdatedAt(_ value: String) -> String {
                    String(
                        format: String(localized: "settings.banlist.error.invalid_updated_at"),
                        value
                    )
                }

                static func tooManyEntries(_ limit: Int) -> String {
                    String(
                        format: String(localized: "settings.banlist.error.too_many_entries"),
                        Int64(limit)
                    )
                }

                static func invalidEntry(format: String, index: Int, reason: String) -> String {
                    String(
                        format: String(localized: "settings.banlist.error.invalid_entry"),
                        format, Int64(index), reason
                    )
                }

                static func duplicateEntry(format: String, index: Int) -> String {
                    String(
                        format: String(localized: "settings.banlist.error.duplicate_entry"),
                        format, Int64(index)
                    )
                }

                enum Reason {
                    static let notObject = String(
                        localized: "settings.banlist.error.reason.not_object"
                    )
                    static let missingCardName = String(
                        localized: "settings.banlist.error.reason.missing_card_name"
                    )
                    static let emptyCardName = String(
                        localized: "settings.banlist.error.reason.empty_card_name"
                    )
                    static let cardNameTooLong = String(
                        localized: "settings.banlist.error.reason.card_name_too_long"
                    )
                    static let invalidSetAbbreviation = String(
                        localized: "settings.banlist.error.reason.invalid_set_abbreviation"
                    )
                    static let invalidDeckLimitID = String(
                        localized: "settings.banlist.error.reason.invalid_deck_limit_id"
                    )

                    static func unknownField(_ field: String) -> String {
                        String(
                            format: String(
                                localized: "settings.banlist.error.reason.unknown_field"
                            ),
                            field
                        )
                    }
                }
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

        enum AICoaching {
            static let sectionTitle = String(localized: "settings.ai.section_title")
            static let toggle = String(localized: "settings.ai.toggle")
            static let footer = String(localized: "settings.ai.footer")
            static let statusOff = String(localized: "settings.ai.status.off")
            static let statusNoKey = String(localized: "settings.ai.status.no_key")
            static let statusReady = String(localized: "settings.ai.status.ready")
            static let keyLabel = String(localized: "settings.ai.key_label")
            static let keyPlaceholder = String(localized: "settings.ai.key_placeholder")
            static let saveKey = String(localized: "settings.ai.save_key")
            static let removeKey = String(localized: "settings.ai.remove_key")
            static let removeConfirmTitle = String(localized: "settings.ai.remove_confirm.title")
            static let removeConfirmMessage = String(localized: "settings.ai.remove_confirm.message")
            static let keySaved = String(localized: "settings.ai.key_saved")
            static let keyRemoved = String(localized: "settings.ai.key_removed")
            static let getKeyLink = String(localized: "settings.ai.get_key_link")
            static let getKeyInstructions = String(localized: "settings.ai.get_key_instructions")
            static let modelLabel = String(localized: "settings.ai.model_label")
            static let modelHint = String(localized: "settings.ai.model_hint")
            static let testButton = String(localized: "settings.ai.test_button")
            static let testing = String(localized: "settings.ai.testing")
            static let testOK = String(localized: "settings.ai.test_ok")
            static let privacyNote = String(localized: "settings.ai.privacy_note")

            static func errorText(_ error: AICoachingError) -> String {
                switch error {
                case .notConfigured:
                    return String(localized: "settings.ai.error.not_configured")
                case .invalidAPIKey:
                    return String(localized: "settings.ai.error.invalid_key")
                case .quotaExceeded(let retryAfterSeconds):
                    if let retryAfterSeconds {
                        return String(
                            format: String(localized: "settings.ai.error.quota_retry"),
                            Int64(retryAfterSeconds)
                        )
                    }
                    return String(localized: "settings.ai.error.quota")
                case .modelUnavailable(let modelID):
                    return String(
                        format: String(localized: "settings.ai.error.model_unavailable"),
                        modelID
                    )
                case .blocked:
                    return String(localized: "settings.ai.error.blocked")
                case .emptyResponse:
                    return String(localized: "settings.ai.error.empty")
                case .invalidResponse:
                    return String(localized: "settings.ai.error.invalid_response")
                case .network:
                    return String(localized: "settings.ai.error.network")
                case .server(let statusCode):
                    return String(
                        format: String(localized: "settings.ai.error.server"),
                        Int64(statusCode)
                    )
                case .cancelled:
                    return String(localized: "settings.ai.error.cancelled")
                }
            }

            static let errorKeychain = String(localized: "settings.ai.error.keychain")
        }

        enum Legal {
            static let sectionTitle = String(localized: "settings.legal.section_title")
            static let privacyTitle = String(localized: "settings.legal.privacy_title")
            static let privacyBody = String(localized: "settings.legal.privacy_body")
            static let disclaimerTitle = String(localized: "settings.legal.disclaimer_title")
            static let disclaimerBody = String(localized: "settings.legal.disclaimer_body")
            static let creditsTitle = String(localized: "settings.legal.credits_title")
            static let creditsBody = String(localized: "settings.legal.credits_body")
            static let versionLabel = String(localized: "settings.legal.version_label")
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
            static let catalogHealth = String(localized: "settings.debug.catalog_health")
            static let duplicateCards = String(localized: "settings.debug.duplicate_cards")
            static let withoutDex = String(localized: "settings.debug.without_dex")
            static let orphanOwnership = String(localized: "settings.debug.orphan_ownership")
            static let duplicateOwnership = String(localized: "settings.debug.duplicate_ownership")
            static let repairOwnership = String(localized: "settings.debug.repair_ownership")
            static let repairDone = String(localized: "settings.debug.repair_done")
            static let catalogHealthy = String(localized: "settings.debug.catalog_healthy")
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
