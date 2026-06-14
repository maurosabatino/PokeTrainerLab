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

                Section("Database") {
                    Button("Aggiorna database") {
                        handleDatabaseUpdate()
                    }
                    .foregroundStyle(PTLColors.binderBlue)

                    if let version = syncStateRepository.syncedVersion {
                        LabeledContent("Versione database", value: "\(version)")
                            .font(.caption)
                            .foregroundStyle(PTLColors.secondaryText)
                    }
                }

                Section("Debug") {
                    LabeledContent("Immagini in cache", value: "\(cachedImageCount)")
                        .foregroundStyle(PTLColors.secondaryText)

                    Button("Svuota cache immagini", role: .destructive) {
                        showImageCacheClearConfirmation = true
                    }

                    Button("Reset totale database", role: .destructive) {
                        showDatabaseResetConfirmation = true
                    }
                }
            }
            .navigationTitle("Impostazioni")
            .task { cachedImageCount = imageCache?.cachedCount ?? 0 }
            .task { await userProfileViewModel.loadDownloadedLanguages() }
            .alert("Database aggiornato", isPresented: $showAlreadyUpdatedAlert) {
                Button("OK") {}
            } message: {
                Text("Il database è già aggiornato alla versione corrente.")
            }
            .alert("Errore", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
            .alert(
                "Scarica \(pendingLanguage?.displayName ?? "")",
                isPresented: $showLanguageDownloadAlert
            ) {
                Button("Scarica") {
                    if let lang = pendingLanguage {
                        handleLanguageChange(lang)
                    }
                }
                Button("Annulla", role: .cancel) { pendingLanguage = nil }
            } message: {
                Text("Le carte in \(pendingLanguage?.displayName ?? "") non sono ancora nel database. Vuoi scaricarle ora?")
            }
            .confirmationDialog(
                "Svuota cache immagini",
                isPresented: $showImageCacheClearConfirmation,
                titleVisibility: .visible
            ) {
                Button("Svuota", role: .destructive) {
                    handleImageCacheClear()
                }
            } message: {
                Text("Tutte le immagini scaricate verranno eliminate e riscaricate al prossimo utilizzo.")
            }
            .confirmationDialog(
                "Reset database",
                isPresented: $showDatabaseResetConfirmation,
                titleVisibility: .visible
            ) {
                Button("Reset e risincronizza", role: .destructive) {
                    handleDatabaseReset()
                }
            } message: {
                Text("Tutte le carte nel database verranno eliminate e riscaricate. L'operazione non può essere annullata.")
            }
        }
    }

    // MARK: - Profilo section

    @ViewBuilder
    private var profiloSection: some View {
        Section("Profilo") {
            if userProfileViewModel.isChangingLanguage {
                languageDownloadProgress
            } else {
                languagePicker
            }

            LabeledContent("Formato competitivo") {
                Picker("", selection: Binding(
                    get: { userProfileViewModel.profile.competitiveFormat },
                    set: { userProfileViewModel.selectCompetitiveFormat($0) }
                )) {
                    ForEach(DeckFormat.allCases, id: \.self) { format in
                        Text(format.rawValue.capitalized).tag(format)
                    }
                }
                .pickerStyle(.segmented)
                .fixedSize()
            }

            LabeledContent("Lingua app") {
                Text("Impostata nelle Preferenze di sistema")
                    .font(.caption)
                    .foregroundStyle(PTLColors.secondaryText)
                    .multilineTextAlignment(.trailing)
            }
        }
    }

    private var languagePicker: some View {
        LabeledContent("Lingua carte") {
            Picker("", selection: Binding(
                get: { userProfileViewModel.profile.cardLanguage },
                set: { selected in
                    if userProfileViewModel.downloadedLanguages.contains(selected) {
                        handleLanguageChange(selected)
                    } else {
                        pendingLanguage = selected
                        showLanguageDownloadAlert = true
                    }
                }
            )) {
                ForEach(userProfileViewModel.availableCardLanguages, id: \.identifier) { lang in
                    Text(lang.displayName).tag(lang)
                }
            }
            .pickerStyle(.menu)
        }
    }

    private var languageDownloadProgress: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            let progress = userProfileViewModel.languageChangeProgress
            HStack {
                PTLInlineLoadingText(text: "Download carte in corso")
                Spacer()
                if let prog = progress {
                    Text("\(prog.completedSets)/\(prog.totalSets)")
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
        let bundleVersion = loadBundleVersion()
        if let saved = syncStateRepository.syncedVersion, saved >= bundleVersion {
            showAlreadyUpdatedAlert = true
        } else {
            syncStateRepository.resetSync()
            onResyncRequested()
        }
    }

    private func handleImageCacheClear() {
        do {
            try imageCache?.clearCache()
            cachedImageCount = imageCache?.cachedCount ?? 0
        } catch {
            errorMessage = "Impossibile svuotare la cache: \(error.localizedDescription)"
        }
    }

    private func handleDatabaseReset() {
        do {
            try onDatabaseReset()
        } catch {
            errorMessage = "Impossibile resettare il database: \(error.localizedDescription)"
        }
    }

    private func loadBundleVersion() -> Int {
        guard let url = Bundle.main.url(forResource: "sets_metadata", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalog = try? JSONDecoder().decode(SetMetadataCatalogDTO.self, from: data)
        else { return 0 }
        return catalog.version
    }
}

#Preview {
    let userDefaults = UserDefaults(suiteName: "settingsPreview") ?? .standard
    let userProfileRepository = UserDefaultsUserProfileRepository(userDefaults: userDefaults)
    let db = { () -> AppDatabase in
        do { return try AppDatabase.makeEmpty() } catch { fatalError("Preview AppDatabase: \(error)") }
    }()
    let useCase = ChangeLanguageUseCase(
        database: db,
        initialSyncUseCase: InitialSyncUseCase(
            database: db,
            expansionLoader: MalieRemoteExpansionLoader(
                endpointBuilder: MalieEndpointBuilder(),
                httpClient: URLSessionMalieHTTPClient(),
                cacheStore: nil,
                logger: nil
            ),
            syncStateRepository: UserDefaultsSyncStateRepository(),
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
