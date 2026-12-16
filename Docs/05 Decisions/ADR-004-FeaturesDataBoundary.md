# ADR-004 — Confine Features → Data: protocolli nel Domain, concreti solo in App

**Date:** 2026-12-15
**Status:** Accepted — implementato nel branch `fix/assessment-p0-p1`
(2026-12-15), in attesa di build/test sul Mac e review di Mauro.

---

## Context

Il flusso di dipendenze dichiarato (`AGENTS.md`, ADR-001) è
`App → Features → PokeTrainerLabDomain ← PokeTrainerLabData`: le feature
dovrebbero conoscere solo protocolli e modelli del Domain, mentre i tipi
concreti del package Data vengono costruiti da `AppDependencyContainer`
e iniettati via init.

L'assessment tecnico del 2026-12-15 (§2.1, §8 P1.5) ha misurato lo
scarto reale sulla baseline `v0.2` @ `35c12e5`: **12 file in `Features/`
importano `PokeTrainerLabData`** —

- `Features/Collection/CollectionView.swift`
- `Features/Collection/Expansion/ExpansionView.swift`
- `Features/Collection/Expansion/ExpansionViewModel.swift`
- `Features/Collection/Import/CollectionImportViewModel.swift`
- `Features/Decks/DeckImport/DeckImportView.swift`
- `Features/Decks/DeckImport/DeckImportViewModel.swift`
- `Features/Decks/DecksView.swift`
- `Features/Home/HomeView.swift`
- `Features/Home/HomeViewModel.swift`
- `Features/InitialSync/InitialSyncViewModel.swift`
- `Features/Settings/SettingsView.swift`
- `Features/Settings/UserProfileViewModel.swift`

In parte è per tipi concreti passati alla UI (es. `AppDatabase` alla
Home per la diagnostica, `SyncOrchestrator` alla Collection), in parte
per default parameter concreti (es. `UserDefaultsUserProfileRepository()`
come default in View/ViewModel Decks) o comodità. Non ci sono cicli né
logica dati nelle View: il problema è che documentazione e codice
divergono, e chi lavora sul repo (umano o agente) si fida della
documentazione. `Docs/agents/architecture.md` descrive onestamente
"Features — imports both packages", `AGENTS.md` dichiara il flusso
stretto: le due descrizioni vanno riallineate a valle di questa
decisione.

Il target app dipendeva anche direttamente dal package GRDB in
`project.yml`, pur non importandolo in nessun file app-level: la
dipendenza diretta viene rimossa in questo branch (vedi residui).

---

## Decision

1. **Le feature dipendono dal Domain, non dai concreti.** Ogni tipo che
   una feature usa davvero e che oggi vive in `PokeTrainerLabData`
   ottiene un protocollo (o un modello di confine) nel layer Domain:
   modelli e copertura sync nel package `PokeTrainerLabDomain`
   (`SyncCoverage`), protocolli specifici dell'app in `Domain/Repositories`
   (`CardSyncService`, `HomeDashboardDataProviding`,
   `CollectionImportFileLoading`), seguendo il precedente app-only di
   `ExpansionViewPreferencesStore`. Le implementazioni restano nel package
   Data o negli adapter di `App/`.
2. **La composizione vive in App.** Solo `App/` (container e
   coordinatori) importa `PokeTrainerLabData` e costruisce i concreti;
   le feature ricevono protocolli via init, come già fa la maggior
   parte del codice. Niente default parameter concreti nelle feature:
   i default, se servono per preview/test, sono mock del Domain.
3. **Eccezioni esplicite, non silenziose.** Se un import di
   `PokeTrainerLabData` in una feature resta perché il costo del
   protocollo supera il beneficio, va elencato nella sezione
   "Residui ed eccezioni" qui sotto con motivazione e condizione di
   revisione. Un import non elencato è un difetto, non una deroga.
4. **Verifica meccanica.** Lo stato del confine si controlla con
   `grep -rn "import PokeTrainerLabData" Features/` e deve dare zero
   risultati, oppure esattamente i file elencati come eccezioni.
   Quando la lista sarà stabile, valutare un gate in CI o una regola
   SwiftLint custom; fino ad allora il controllo è in review.

## Consequences

**Positive:**

- `AGENTS.md`, `Docs/agents/architecture.md` e codice tornano a dire la
  stessa cosa; gli agenti smettono di ereditare un modello sbagliato.
- Le feature diventano testabili con mock del Domain senza trascinarsi
  GRDB e il package Data.
- v0.4/v0.5 (statistiche, meta) si appoggiano a protocolli stabili
  invece che ai concreti di sync/persistenza.

**Negative:**

- Più protocolli e modelli di confine da mantenere, alcuni usati da una
  sola feature (diagnostica Home in primis): è il costo dichiarato
  della regola, da tenere proporzionato — protocollo piccolo e
  specifico, non un'astrazione generale del Data layer.
- `AppDependencyContainer` cresce di factory/adapter; se diventa
  illeggibile, si spezza per area, non si aggira il confine.

## Alternatives considered

- **Accettare lo stato attuale e correggere solo la documentazione**
  ("Features può importare Data per tipi di composizione") — scartata
  come regola generale: gli import attuali non sono solo tipi di
  composizione (default concreti, `AppDatabase` in View), e la deroga
  senza elenco è esattamente l'erosione segnalata dall'assessment.
  Resta valida come eccezione puntuale documentata (punto 3).
- **Spostare le feature dentro un package SPM** per rendere il confine
  imposto dal compilatore — rinviata: è la forma più forte della
  regola, ma è un refactor strutturale (target, risorse, L10n) che
  non serve per chiudere la breccia attuale; da rivalutare se le
  eccezioni ricrescono.

---

## Residui ed eccezioni

Esito nel branch `fix/assessment-p0-p1`: **zero import
`PokeTrainerLabData` in `Features/`** (verifica statica
`grep -rn "import PokeTrainerLabData" Features/` → nessun risultato).
Nessuna deroga residua.

| File | Tipo/i Data usati prima | Esito |
|---|---|---|
| `Features/Collection/CollectionView.swift` | `SyncOrchestrator` | `any CardSyncService` iniettato |
| `Features/Collection/Expansion/ExpansionView.swift` | `SyncOrchestrator` | `any CardSyncService` iniettato |
| `Features/Collection/Expansion/ExpansionViewModel.swift` | `SyncOrchestrator`, `SyncResult` | `CardSyncService` + `CardSyncSummary` con `SyncCoverage` |
| `Features/Collection/Import/CollectionImportViewModel.swift` | `CollectionCSVFileLoader` | `CollectionImportFileLoading` iniettato |
| `Features/Decks/DeckImport/DeckImportView.swift` | `UserDefaultsUserProfileRepository` default | repository iniettato, nessun default concreto |
| `Features/Decks/DeckImport/DeckImportViewModel.swift` | `UserDefaultsUserProfileRepository` default | repository iniettato, nessun default concreto |
| `Features/Decks/DecksView.swift` | `UserDefaultsUserProfileRepository` default | repository iniettato, nessun default concreto |
| `Features/Home/HomeView.swift` | `AppDatabase` | `HomeDashboardDataProviding` iniettato |
| `Features/Home/HomeViewModel.swift` | `AppDatabase`, diagnostica SQL | aggregati language-scoped via protocollo; niente catalogo intero |
| `Features/InitialSync/InitialSyncViewModel.swift` | `SyncOrchestrator`, `SyncResult` | `CardSyncService` + `CardSyncSummary` |
| `Features/Settings/SettingsView.swift` | concreti Data/container | factory/adapter da `AppDependencyContainer`, tipi Domain nelle feature |
| `Features/Settings/UserProfileViewModel.swift` | `SyncOrchestrator`, `SyncResult` | `CardSyncService` + `CardSyncSummary` |

Nuovi confini:

- `Domain/Repositories/CardSyncService.swift` — sync metadata/carte e
  lettura file CSV import; adapter in `App/CardSyncServiceAdapter.swift`.
- `Domain/Repositories/HomeDashboardDataProviding.swift` — aggregati Home
  e diagnostica; adapter SQL in `App/HomeDashboardDataAdapter.swift`.
- `PokeTrainerLabDomain/.../Models/Sync/SyncCoverage.swift` — copertura
  attesa/ottenuta condivisa da Data e feature senza importare Data.

Dipendenza diretta GRDB del target app/test: **rimossa da `project.yml`**
(nessun file app-level importa GRDB; resta dipendenza transitiva del
package `PokeTrainerLabData`). Richiede `make generate` sul Mac.

`Docs/agents/architecture.md` è riallineato in questo branch. `AGENTS.md`
dichiarava già il flusso corretto e non richiede modifiche.
