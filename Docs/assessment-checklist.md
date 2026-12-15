# Checklist assessment tecnico/UX — 2026-12-15

Stato degli interventi consigliati dal report di analisi tecnica e UX
del 2026-12-15 (baseline `v0.2` @ `35c12e5`), §8. Questo file è la
checklist viva richiesta dal report (§3.3): ogni voce ha uno stato
onesto, non aspirazionale. Aggiornarlo nello stesso branch/PR che
chiude una voce.

Legenda stati: **fatto in questo branch** (codice/docs presenti, da
verificare con build/test sul Mac) · **parziale dichiarato** · **da decidere**
(gate P2: serve una decisione di Mauro prima del codice) · **aperto**.

> Nota di metodo: le fix di questo branch sono state preparate senza
> toolchain Swift/Xcode disponibile (solo lettura statica). "Fatto"
> significa "patch presente", non "compilato/testato": la verifica è
> `make generate`, build e test sul Mac, più il primo run della CI.

---

## P0 — prima di aggiungere nuovi dati utente (v0.4)

| # | Intervento (§8) | Stato | Note |
|---|---|---|---|
| P0.1 | Sync parziale esplicito: copertura attesa/ottenuta, soglia, retry, UI vuoto/fallito/parziale + test fallimenti dettaglio | fatto in questo branch | `SyncCoverage` nel Domain, data source TCGDex/Malie con failure aggregate, `SyncOrchestrator` con soglia 100% di default e failure aggregate per scope required, log, UI InitialSync/Expansion/Settings con stato parziale e retry mirato per set/lingua. Test Domain/Data con fallimenti dettaglio simulati. |
| P0.2 | Backup/export completo: collezione, mazzi, profilo (ShareLink/fileExporter) | fatto in questo branch | Settings → Backup ed export: CSV collezione simmetrico all’import, JSON versionato v1 con mazzi+profilo, ShareLink, ripristino JSON mazzi/profilo; collezione ripristinabile con import CSV esistente. iCloud non implementato: stub documentato come non collegato/non disponibile. Test serializer/round-trip. |
| P0.3 | `card(id:language:)` | fatto in questo branch | Lookup ambiguo rimosso da protocollo, GRDB e mock; audit chiamanti completato via grep. Test multi-lingua con stesso id in inglese/italiano e lingua assente. |

## P1 — chiusura v0.2/v0.3

| # | Intervento (§8) | Stato | Note |
|---|---|---|---|
| P1.4 | CI minima: build app + test package + SwiftLint su PR/push | preparata, attivazione bloccata da permessi GitHub App | Workflow completo in `Docs/assessment-ci-workflow.yml` (runner macos-26, XcodeGen, build unsigned, `swift test` Domain/Data, SwiftLint gate file cambiati + report completo). La push di `.github/workflows/ci.yml` è stata rifiutata con 403 “Resource not accessible by integration”: serve permesso workflows alla Muse GitHub App oppure spostare manualmente il file in `.github/workflows/ci.yml`. Test app-level `Tests/` non ancora in CI (destination simulatore da pinnare). |
| P1.5 | Confine Features→Data | fatto in questo branch + ADR Accepted | Zero import `PokeTrainerLabData` in `Features/`; protocolli `CardSyncService`, `HomeDashboardDataProviding`, `CollectionImportFileLoading`, adapter in App, nessun default concreto. ADR-004 Accepted con tabella dei 12 file. Rimossa anche dipendenza GRDB diretta da `project.yml` (serve `make generate`). |
| P1.6 | Home senza catalogo intero: aggregati SQL language-scoped, diagnostica separata | fatto in questo branch | Aggregati SQL per conteggi/progresso serie/set in evidenza/ownership per deck-limit; Home carica solo set in evidenza e lookup deck-limit del mazzo attivo. Diagnostica resta superficie separata. Rimossi conteggi diagnostici non usati e statistiche simulate residue. |
| P1.7 | Accessibilità: label VoiceOver griglie/bulk selection, Dynamic Type XXL, contrasto badge, haptics | fatto in questo branch, verifica device aperta | Label L10n su thumbnail/slot con possesso e selezione, trait selected, label contatori ownership, badge con testo multilinea, token overlay/contrasto, haptics selezione/ownership. Resta verifica VoiceOver + Dynamic Type XXL su device/simulatore. |
| P1.8 | Test di migrazione + `updated_at` ownership (preparazione schema v2) | parziale dichiarato | Test migrazione v1→riapertura con ownership/catalogo/pricing aggiunti; eserciteranno la futura v2. `updated_at` NON aggiunto: richiede nuova migrazione/schema rilasciato e decisione esplicita prima di v0.4; nessuna migrazione inventata in questo branch. |
| P1.9 | Chiusura eccezioni regole: errorMessage in L10n, colori overlay in token, `SetsView` orfana | fatto in questo branch | errorMessage hardcoded rimossi nelle superfici toccate e chiavi it/en aggiunte; colori overlay/energia in token `PTLColors`; `SetsView` orfana rimossa (zero riferimenti). Restano eventuali stringhe hardcoded preesistenti fuori dalle superfici assessment. |

## P2 — gate da decidere prima di v0.5 / distribuzione

Queste voci **non** sono state implementate: richiedono una decisione
esplicita. La colonna "decisione richiesta" dice cosa serve per
sbloccarle.

| # | Gate (§8) | Stato | Decisione richiesta |
|---|---|---|---|
| P2.10 | Fonte dati meta/tornei (v0.5) | da decidere | Quale fonte, con valutazione legale/ToS prima del codice; piano B se la fonte sparisce o vieta l'uso. Niente scraping fragile senza alternativa. |
| P2.11 | Swift 6: lane strict concurrency in CI, poi rimozione `nonisolated(unsafe)` / `@unchecked Sendable` | da decidere | Quando attivare `SWIFT_STRICT_CONCURRENCY=complete` come job CI non bloccante e con quale orizzonte migrare `SWIFT_VERSION` oltre 5.10. La CI attuale non include ancora questa lane. |
| P2.12 | Snapshot test temi (schermate chiave × 3 temi × light/dark) | da decidere | Libreria di snapshot (nuova dipendenza: serve approvazione esplicita da AGENTS.md) o soluzione senza dipendenze; quali schermate sono "chiave". |
| P2.13a | Destino provider Malie (implementato, testato, non collegato) | da decidere | Tenerlo vivo (test di integrazione periodico + selezione esplicita), archiviarlo fuori dal package o rimuoverlo. Finché resta, i mapper restano doppi. |
| P2.13b | Destino `tools/ASEF` e tooling meta nel repo app | da decidere | Resta nel repo, si sposta o si archivia. Nota: il Makefile lo referenzia come `Tools/ASEF` mentre la cartella è `tools/ASEF` (case-sensitive su alcuni filesystem): verificare. |
| P2.13c | Mock data e diagnostica in release | da decidere | `Resources/MockData` (~1,3 MB) è nel target app via `project.yml` ma nessun codice Swift lo referenzia (grep 2026-12-15); non esiste un flag di configurazione già previsto per escluderlo solo in Release, e XcodeGen non offre un'esclusione per-configurazione banale. Opzioni: rimuoverlo dal target (se davvero inutilizzato anche per preview/debug manuali), spostarlo in un target di test/preview, o introdurre una configurazione dedicata. Stessa decisione per la sezione Debug/Diagnostica in Settings (oggi visibile anche in release): nascondere con `#if DEBUG` è una modifica Features, fuori da questo ambito. |
| P2.14a | Privacy manifest | fatto in questo branch | `Resources/PrivacyInfo.xcprivacy` incluso nelle resources via `project.yml` (**richiede `make generate`**): nessun tracking/raccolta dati; UserDefaults `CA92.1`; file timestamp `C617.1` per il cap LRU della cache immagini. GRDB fornisce un proprio manifest nel package: da verificare nel privacy report di Xcode al primo archive, non duplicato qui. |
| P2.14b | Privacy policy + label App Store | da decidere | Testo e URL della policy, risposte App Privacy (chiamate TCGDex, nessun tracking) — servono solo se si punta a TestFlight esterno/App Store. |
| P2.14c | IP Pokémon/Nintendo: disclaimer, nome/icona, rischio review 5.2 | da decidere | Decisione consapevole sul livello di distribuzione (personale / TestFlight ristretto / pubblico) prima di investire in v0.5+; disclaimer di non affiliazione in ogni caso consigliato. |
| P2.15 | Cache immagini con cap LRU + spazio occupato | fatto in questo branch | `ImageDiskCache`: cap disco default 512 MiB, eviction LRU, `diskUsageBytes`, `enforceDiskCap()`. Settings Debug mostra conteggio e spazio occupato. Resta da valutare prune all’avvio per cache preesistenti già sopra cap (oggi alla prima scrittura o via API). |

## Fuori checklist ma emersi durante le fix

- Doppia convenzione ADR: `Docs/05 Decisions/ADR-00X` e
  `Docs/decisions/ADR-0001`. ADR-004 segue la prima (numerazione
  001–003); valutare una cartella unica.
- `Package.resolved` non committato (in `.gitignore`): in CI la
  risoluzione GRDB può derivare tra run. Valutare di committarlo per
  build riproducibili.
- Versione marketing 0.1.0 / build 1 e assenza di lane di
  archiviazione: parte della release engineering P2.14, da decidere
  insieme al livello di distribuzione.
