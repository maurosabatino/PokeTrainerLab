import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

struct SettingsView: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let offlineDownloads: OfflineDownloadManager?
    private let deckRepository: DeckRepository
    private let cardRepository: CardRepository
    private let cardSetRepository: CardSetRepository
    private let cardOwnershipRepository: CardOwnershipRepository
    private let userProfileRepository: any UserProfileRepository
    private let appearance: AppAppearance
    private let collectionImportRepository: any CollectionImportRepository
    private let fileLoader: any CollectionImportFileLoading
    private let logger: AppLogger
    private let onCollectionImported: () -> Void
    private let userDataSyncEngine: any UserDataSyncEngine
    private let banListRepository: any BanListRepository
    private let aiCoachingWorkspace: AICoachingWorkspace
    private let cardTraderWorkspace: CardTraderWorkspace
    private let marketplacePreferencesStore: MarketplacePreferencesStore
    let syncStateRepository: SyncStateRepository
    let onDatabaseReset: () -> Void
    let onResyncRequested: () -> Void
    let onLanguageChanged: () -> Void

    @State private var userProfileViewModel: UserProfileViewModel
    @State private var backupViewModel: BackupExportViewModel
    @State private var showAlreadyUpdatedAlert = false
    @State private var showDatabaseResetConfirmation = false
    @State private var showLanguageDownloadAlert = false
    @State private var pendingLanguage: CardLanguage?
    @State private var displayNameDraft: String?
    @State private var errorMessage: String?

    init(
        dependencies: SettingsDependencies,
        onLanguageChanged: @escaping () -> Void,
        onDatabaseReset: @escaping () -> Void,
        onResyncRequested: @escaping () -> Void,
        onCollectionImported: @escaping () -> Void = {},
        offlineDownloads: OfflineDownloadManager? = nil
    ) {
        self.offlineDownloads = offlineDownloads
        deckRepository = dependencies.deckRepository
        cardRepository = dependencies.cardRepository
        cardSetRepository = dependencies.cardSetRepository
        cardOwnershipRepository = dependencies.cardOwnershipRepository
        userProfileRepository = dependencies.userProfileRepository
        appearance = dependencies.appearance
        collectionImportRepository = dependencies.collectionImportRepository
        fileLoader = dependencies.fileLoader
        logger = dependencies.logger
        self.onCollectionImported = onCollectionImported
        userDataSyncEngine = dependencies.userDataSyncEngine
        banListRepository = dependencies.banListRepository
        aiCoachingWorkspace = dependencies.aiCoachingWorkspace
        cardTraderWorkspace = dependencies.cardTraderWorkspace
        marketplacePreferencesStore = dependencies.marketplacePreferencesStore
        syncStateRepository = dependencies.syncStateRepository
        self.onLanguageChanged = onLanguageChanged
        self.onDatabaseReset = onDatabaseReset
        self.onResyncRequested = onResyncRequested
        _userProfileViewModel = State(
            initialValue: UserProfileViewModel(
                userProfileRepository: dependencies.userProfileRepository,
                syncOrchestrator: dependencies.cardSyncService,
                cardRepository: dependencies.cardRepository
            )
        )
        _backupViewModel = State(
            initialValue: BackupExportViewModel(
                cardRepository: dependencies.cardRepository,
                cardOwnershipRepository: dependencies.cardOwnershipRepository,
                deckRepository: dependencies.deckRepository,
                userProfileRepository: dependencies.userProfileRepository,
                deckNoteRepository: dependencies.deckNoteRepository,
                competitionRepository: dependencies.competitionBackupRepository,
                deepCollectionRepository: dependencies.deepCollectionRepository,
                logger: dependencies.logger
            )
        )
    }

    var body: some View {
        List {
                profiloSection

                PlayProfileSection(viewModel: userProfileViewModel)

                if let offlineDownloads {
                    OfflineDownloadSection(manager: offlineDownloads)
                }

                Section(L10n.Appearance.title) {
                    AppearancePicker(appearance: appearance)
                        .listRowBackground(appTheme.palette.background)
                        .listRowSeparator(.hidden)
                }

                Section(L10n.CollectionImport.title) {
                    NavigationLink {
                        CollectionImportView(
                            repository: collectionImportRepository,
                            fileLoader: fileLoader,
                            language: userProfileViewModel.profile.cardLanguage,
                            logger: logger, onImported: onCollectionImported
                        )
                    } label: {
                        Label(L10n.CollectionImport.title, systemImage: "square.and.arrow.down")
                    }
                }

                BackupSection(viewModel: backupViewModel)

                CloudSyncSection(engine: userDataSyncEngine)

                BanListSection(repository: banListRepository, logger: logger)

                AICoachingSection(workspace: aiCoachingWorkspace)

                MarketplaceSection(store: marketplacePreferencesStore)

                CardTraderSection(workspace: cardTraderWorkspace)

                RotationNotificationsSection(
                    deckRepository: deckRepository,
                    cardRepository: cardRepository,
                    userProfileRepository: userProfileRepository,
                    logger: logger
                )

                Section(L10n.Settings.Database.sectionTitle) {
                    Button(L10n.Settings.Database.updateButton) {
                        handleDatabaseUpdate()
                    }
                    .foregroundStyle(appTheme.palette.accentText)

                    if let version = syncStateRepository.syncedVersion {
                        LabeledContent(L10n.Settings.Database.versionLabel, value: "\(version)")
                            .font(.caption)
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                }

                HelpSection()

                LegalSection()

                NavigationLink(L10n.Settings.Audit.title) {
                    CatalogAuditView(service: CatalogAuditService(cards: cardRepository, sets: cardSetRepository,
                                                                 ownership: cardOwnershipRepository))
                }
                .accessibilityIdentifier("settings.catalogAudit")

                CatalogHealthSection(
                    cardRepository: cardRepository,
                    cardOwnershipRepository: cardOwnershipRepository,
                    logger: logger
                )

                Section(L10n.Settings.Debug.sectionTitle) {
                    Button(L10n.Settings.Debug.resetDatabaseButton, role: .destructive) {
                        showDatabaseResetConfirmation = true
                    }
                }
            }
            .listSectionSpacing(.custom(PTLSpacing.lg))
            .scrollContentBackground(.hidden)
            .background(appTheme.palette.background)
            .navigationTitle(L10n.Settings.title)
            .navigationBarTitleDisplayMode(.inline)
            .task {
                displayNameDraft = userProfileViewModel.profile.displayName
                await userProfileViewModel.loadDownloadedLanguages()
            }
            .onDisappear {
                if let displayNameDraft { userProfileViewModel.updateDisplayName(displayNameDraft) }
            }
            // Editing first/last name in the Play! section syncs the
            // display name; keep this section's draft in step so the
            // onDisappear save above cannot resurrect the old name.
            .onChange(of: userProfileViewModel.profile.displayName) { _, newName in
                if displayNameDraft != newName { displayNameDraft = newName }
            }
            .alert(L10n.Settings.Database.alreadyUpdatedTitle, isPresented: $showAlreadyUpdatedAlert) {
                Button(L10n.Common.ok) {}
            } message: {
                Text(L10n.Settings.Database.alreadyUpdatedMessage)
            }
            .alert(L10n.Common.errorTitle, isPresented: errorAlertBinding) {
                Button(L10n.Common.ok) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
            .alert(
                L10n.Settings.Profile.downloadConfirmTitle(pendingLanguage?.displayName ?? ""),
                isPresented: $showLanguageDownloadAlert
            ) {
                Button(L10n.Settings.Profile.downloadConfirmButtonConfirm) {
                    if let lang = pendingLanguage {
                        handleLanguageChange(lang)
                    }
                }
                Button(L10n.Settings.Profile.downloadConfirmButtonCancel, role: .cancel) { pendingLanguage = nil }
            } message: {
                Text(L10n.Settings.Profile.downloadConfirmMessage(pendingLanguage?.displayName ?? ""))
            }
            .confirmationDialog(
                L10n.Settings.Debug.resetDatabaseDialogTitle,
                isPresented: $showDatabaseResetConfirmation,
                titleVisibility: .visible
            ) {
                Button(L10n.Settings.Debug.resetDatabaseDialogButton, role: .destructive) {
                    handleDatabaseReset()
                }
            } message: {
                Text(L10n.Settings.Debug.resetDatabaseDialogMessage)
            }
    }

    // MARK: - Profilo section

    private var profiloSection: some View {
        Section(L10n.Settings.Profile.sectionTitle) {
            LabeledContent(L10n.Settings.Profile.displayNameLabel) {
                TextField(
                    L10n.Settings.Profile.displayNamePlaceholder,
                    text: Binding(get: { displayNameDraft ?? "" }, set: { displayNameDraft = $0 })
                )
                .multilineTextAlignment(.trailing)
                .textInputAutocapitalization(.words)
                .onSubmit { if let displayNameDraft { userProfileViewModel.updateDisplayName(displayNameDraft) } }
            }

            if userProfileViewModel.isChangingLanguage {
                languageDownloadProgress
            } else {
                languagePicker
            }

            LabeledContent(L10n.Settings.Profile.competitiveFormatLabel) {
                // Segmented control truncates at accessibility Dynamic Type
                // sizes; the menu style keeps every format readable there.
                if dynamicTypeSize.isAccessibilitySize {
                    competitiveFormatPicker.pickerStyle(.menu)
                } else {
                    competitiveFormatPicker.pickerStyle(.segmented)
                }
            }

            if let syncWarning = userProfileViewModel.syncWarning {
                Label(syncWarning, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.warning)
            }

            LabeledContent(L10n.Settings.Profile.appLanguageLabel) {
                Text(L10n.Settings.Profile.appLanguageNote)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
                    .multilineTextAlignment(.trailing)
            }
        }
    }

    private var competitiveFormatPicker: some View {
        Picker(L10n.Settings.Profile.competitiveFormatLabel, selection: competitiveFormatBinding) {
            ForEach(DeckFormat.allCases, id: \.self) { format in
                Text(format.rawValue.capitalized).tag(format)
            }
        }
        .labelsHidden()
    }

    private var errorAlertBinding: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: {
                if !$0 {
                    errorMessage = nil
                }
            }
        )
    }

    private var competitiveFormatBinding: Binding<DeckFormat> {
        Binding(
            get: { userProfileViewModel.profile.competitiveFormat },
            set: { userProfileViewModel.selectCompetitiveFormat($0) }
        )
    }

    private var cardLanguageBinding: Binding<CardLanguage> {
        Binding(
            get: { userProfileViewModel.profile.cardLanguage },
            set: { selected in
                if userProfileViewModel.downloadedLanguages.contains(selected) {
                    handleLanguageChange(selected)
                } else {
                    pendingLanguage = selected
                    showLanguageDownloadAlert = true
                }
            }
        )
    }

    private var languagePicker: some View {
        LabeledContent(L10n.Settings.Profile.cardLanguageLabel) {
            Picker(L10n.Settings.Profile.cardLanguageLabel, selection: cardLanguageBinding) {
                ForEach(userProfileViewModel.availableCardLanguages, id: \.identifier) { lang in
                    Text(lang.displayName).tag(lang)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
        }
    }

    private var languageDownloadProgress: some View {
        // SyncOrchestrator doesn't yet stream progress to UI — show an
        // indeterminate spinner while the per-language sync runs.
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            HStack {
                PTLInlineLoadingText(text: L10n.Settings.Profile.downloading)
                Spacer()
            }
            ProgressView()
                .progressViewStyle(.linear)
                .tint(appTheme.palette.accent)
        }
        .padding(.vertical, PTLSpacing.xxs)
    }

    // MARK: - Handlers

    private func handleLanguageChange(_ language: CardLanguage) {
        pendingLanguage = nil
        Task {
            await userProfileViewModel.selectCardLanguage(language)
            if userProfileViewModel.error == nil {
                onLanguageChanged()
            } else {
                errorMessage = userProfileViewModel.error
            }
        }
    }

    private func handleDatabaseUpdate() {
        // With a dynamic catalog there is no static bundle version to compare.
        // Always trigger a fresh resync so new sets fetched from the CDN are picked up.
        syncStateRepository.resetSync()
        onResyncRequested()
    }

    private func handleDatabaseReset() {
        onDatabaseReset()
    }
}
