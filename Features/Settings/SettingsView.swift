import SwiftUI

struct SettingsView: View {
    let syncStateRepository: SyncStateRepository
    let imageCache: ImageDiskCache?
    let onDatabaseReset: () throws -> Void
    let onResyncRequested: () -> Void
    let onLanguageChanged: () -> Void

    @State private var userProfileViewModel: UserProfileViewModel
    @State private var showAlreadyUpdatedAlert = false
    @State private var showDatabaseResetConfirmation = false
    @State private var showImageCacheClearConfirmation = false
    @State private var showLanguageDownloadAlert = false
    @State private var pendingLanguage: CardLanguage?
    @State private var cachedImageCount = 0
    @State private var errorMessage: String?

    init(
        syncStateRepository: SyncStateRepository,
        imageCache: ImageDiskCache?,
        userProfileRepository: any UserProfileRepository,
        changeLanguageUseCase: ChangeLanguageUseCase,
        onLanguageChanged: @escaping () -> Void,
        onDatabaseReset: @escaping () throws -> Void,
        onResyncRequested: @escaping () -> Void
    ) {
        self.syncStateRepository = syncStateRepository
        self.imageCache = imageCache
        self.onLanguageChanged = onLanguageChanged
        self.onDatabaseReset = onDatabaseReset
        self.onResyncRequested = onResyncRequested
        _userProfileViewModel = State(
            initialValue: UserProfileViewModel(
                userProfileRepository: userProfileRepository,
                changeLanguageUseCase: changeLanguageUseCase
            )
        )
    }

    var body: some View {
        NavigationStack {
            List {
                profiloSection

                Section(L10n.Settings.Database.sectionTitle) {
                    Button(L10n.Settings.Database.updateButton) {
                        handleDatabaseUpdate()
                    }
                    .foregroundStyle(PTLColors.binderBlue)

                    if let version = syncStateRepository.syncedVersion {
                        LabeledContent(L10n.Settings.Database.versionLabel, value: "\(version)")
                            .font(.caption)
                            .foregroundStyle(PTLColors.secondaryText)
                    }
                }

                Section(L10n.Settings.Debug.sectionTitle) {
                    LabeledContent(L10n.Settings.Debug.imageCacheLabel, value: "\(cachedImageCount)")
                        .foregroundStyle(PTLColors.secondaryText)

                    Button(L10n.Settings.Debug.clearImageCacheButton, role: .destructive) {
                        showImageCacheClearConfirmation = true
                    }

                    Button(L10n.Settings.Debug.resetDatabaseButton, role: .destructive) {
                        showDatabaseResetConfirmation = true
                    }
                }
            }
            .navigationTitle(L10n.Settings.title)
            .task { cachedImageCount = await imageCache?.cachedCount ?? 0 }
            .task { await userProfileViewModel.loadDownloadedLanguages() }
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
                L10n.Settings.Debug.clearImageCacheDialogTitle,
                isPresented: $showImageCacheClearConfirmation,
                titleVisibility: .visible
            ) {
                Button(L10n.Settings.Debug.clearImageCacheDialogButton, role: .destructive) {
                    Task {
                        do {
                            try await handleImageCacheClear()
                        } catch {
                            errorMessage = "Impossibile svuotare la cache: \(error.localizedDescription)"
                        }
                    }
                }
            } message: {
                Text(L10n.Settings.Debug.clearImageCacheDialogMessage)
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
    }

    // MARK: - Profilo section

    private var profiloSection: some View {
        Section(L10n.Settings.Profile.sectionTitle) {
            if userProfileViewModel.isChangingLanguage {
                languageDownloadProgress
            } else {
                languagePicker
            }

            LabeledContent(L10n.Settings.Profile.competitiveFormatLabel) {
                Picker(L10n.Settings.Profile.competitiveFormatLabel, selection: competitiveFormatBinding) {
                    ForEach(DeckFormat.allCases, id: \.self) { format in
                        Text(format.rawValue.capitalized).tag(format)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()
            }

            LabeledContent(L10n.Settings.Profile.appLanguageLabel) {
                Text(L10n.Settings.Profile.appLanguageNote)
                    .font(.caption)
                    .foregroundStyle(PTLColors.secondaryText)
                    .multilineTextAlignment(.trailing)
            }
        }
    }

    private var errorAlertBinding: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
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
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            let progress = userProfileViewModel.languageChangeProgress
            HStack {
                PTLInlineLoadingText(text: L10n.Settings.Profile.downloading)
                Spacer()
                if let prog = progress {
                    Text(L10n.Settings.Profile.progress(completed: prog.completedSets, total: prog.totalSets))
                        .font(.caption)
                        .foregroundStyle(PTLColors.secondaryText)
                }
            }
            ProgressView(value: progress?.fraction ?? 0)
                .tint(PTLColors.accent)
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

    private func handleImageCacheClear() async throws {
        try await imageCache?.clearCache()
        cachedImageCount = await imageCache?.cachedCount ?? 0
    }

    private func handleDatabaseReset() {
        do {
            try onDatabaseReset()
        } catch {
            errorMessage = "Impossibile resettare il database: \(error.localizedDescription)"
        }
    }
}

#Preview {
    let userDefaults = UserDefaults(suiteName: "settingsPreview") ?? .standard
    let userProfileRepository = UserDefaultsUserProfileRepository(userDefaults: userDefaults)
    let db = { () -> AppDatabase in
        do { return try AppDatabase.makeEmpty() } catch { fatalError("Preview AppDatabase: \(error)") }
    }()
    let httpClient = URLSessionHTTPDataClient()
    let malieEndpointBuilder = MalieEndpointBuilder()
    let useCase = ChangeLanguageUseCase(
        database: db,
        catalogBuilder: DynamicSetCatalogBuilder(
            malieSetIndexLoader: MalieRemoteSetIndexLoader(
                endpointBuilder: malieEndpointBuilder,
                httpClient: httpClient,
                cacheStore: nil
            ),
            httpClient: httpClient,
            endpointBuilder: TCGDexEndpointBuilder(),
            cacheStore: nil,
            logger: nil
        ),
        setCardDownloadUseCase: SetCardDownloadUseCase(
            database: db,
            expansionLoader: MalieRemoteExpansionLoader(
                endpointBuilder: malieEndpointBuilder,
                httpClient: httpClient,
                cacheStore: nil,
                logger: nil
            ),
            tcgDexLoader: TCGDexRemoteExpansionLoader(
                httpClient: httpClient,
                logger: nil
            ),
            logger: nil
        ),
        userProfileRepository: userProfileRepository
    )
    SettingsView(
        syncStateRepository: UserDefaultsSyncStateRepository(
            defaults: userDefaults
        ),
        imageCache: nil,
        userProfileRepository: userProfileRepository,
        changeLanguageUseCase: useCase,
        onLanguageChanged: {},
        onDatabaseReset: {},
        onResyncRequested: {}
    )
}
