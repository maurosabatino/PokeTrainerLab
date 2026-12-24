# macOS: vertical slice nativa

`PokeTrainerLabMac` è un target application macOS indipendente nel progetto XcodeGen. Dipende dai package locali Domain e Data, non dal target iOS, dal widget o dal Design System UIKit. Il catalogo versionato `PokeTrainerLabData/Catalog` (risorsa SPM) ha una sola origine. Nessuna copia manuale e nessuna branch di codice tramite `#if os(...)`.

## Avvio e uso

```sh
make mac-run # generate, build e avvio locale
make mac-build # solo compilazione
make mac-test # UI test (richiede sessione grafica/automazione Xcode disponibile)
```

Il primo avvio apre un database locale dedicato e usa `CatalogSnapshotSeeder.seedBundledIfEmpty` in background. I successivi avvii non reimportano un catalogo già presente. La sidebar SwiftUI mostra le serie/espansioni italiane e giapponesi; la colonna centrale usa `CardSummary`, ordinamento naturale, griglia lazy e ricerca locale. L'inspector mostra l'identità della variante, la sua immagine e i metadati essenziali. Il caricamento immagini usa ImageIO su actor con cache decodificata limitata; l'UI del Mac resta specifica per piattaforma.

## Confini e dati

- `MacApp/` contiene l'entry point e la navigazione macOS. Domain e Data sono condivisi; il target iOS mantiene UI e scheme invariati.
- `~/Library/Application Support/PokeTrainerLabMac/` ospita catalogo e archivio mazzi distinti. Non accede né scrive al database/archivio iOS; non attiva CloudKit. La lista mazzi usa `FileDeckRepository` con percorso esplicito, non è ancora l'editor.
- Il catalogo Pocket, la collezione, l'importazione/modifica del mazzo, gli effetti Metal e lo storico prezzi non sono ancora portati in questa slice. Non si simulano dati personali o funzionalità inesistenti.
- Il prossimo incremento è uno state/use-case condiviso per editing delle quantità e sostituzione atomica di ristampe (legalità + disponibilità); workspace desktop con catalogo, mazzo e inspector. Il coordinamento UI rimane indipendente da iOS. CloudKit va attivato solo dopo aver verificato entitlement, identità, bootstrap e assenza di tombstone da archivi vuoti.

## Evidenza sul Mac di sviluppo

- Build Debug riuscita su Apple Silicon; Mach-O `platform MACOS`, minOS 14.0 (non Catalyst / Designed for iPad).
- Primo avvio reale: `catalog.sqlite` dedicato, `PRAGMA quick_check=ok`, 50.924 varianti fisiche (34.483 IT, 16.441 JP), 387 espansioni e 31 serie. Le righe di catalogo quarantinate (ad esempio per set orfano) non vengono inventate o rese visibili.
- Tutti gli scheme iOS già presenti restano generati. Nessun file sorgente iOS o del dominio/dati è cambiato.

- Il test UI si compila, ma il runner di Xcode (anche con firma ad hoc) non ha avviato il test nella sessione remota; entrambe le attese sono state interrotte dopo oltre due minuti senza esecuzione. Resta da verificare la navigazione interattiva prima del merge.

## Workspace desktop (prima beta visiva)

- Sidebar nativa con serie e loghi, Home, espansioni internazionali e giapponesi, Pocket separato, collezione e mazzi. Le statistiche distinguono stampe numerate, finiture e carte possedute; viste griglia, tabella e binder con preferenze persistenti.
- Inspector e dettaglio a finestra piena: pannelli Panoramica/Gioco/Collezione/Mercato/Stampe e varianti, simboli di rarità e immagini energia condivisi con iOS. Ristampe risolte dal caso d'uso Domain, separate dalle finiture della stessa stampa. Lente con zoom e inclinazione al puntatore; usa gli stessi shader Metal e piani verificati Live/Malie, limitati alla carta in focus.
- Tutti i temi originali usano gli stessi file di palette/registry; un adattatore NSColor rende i colori dinamici su macOS, mentre UIKit resta nell'adattatore iOS. Sidebar, toolbar, menu e preferenze sono native; controlli fluttuanti Liquid Glass su macOS 26+.
- Collezione locale: contatori per variante e anteprima CSV Dex con merge idempotente esplicito. Quotazioni su richiesta attraverso il provider SPM e proiezione per identità verificata; nessun prezzo inventato per asset senza fonte.
- Deck Builder: bozza locale, aggiunta/modifica quantità, import testuale, alternative possedute, sostituzione atomica attraverso il Domain condiviso, annullamento senza scritture e salvataggio esplicito. Questa beta è limitata a Standard internazionale; validazione completa, drag/drop, storico, competizione, Pokédex, CardTrader BYOK e sincronizzazione restano incrementi successivi.
- iCloud è intenzionalmente **non attivo**: nessun entitlement CloudKit né scrittura sul container iOS. La beta non può sovrascrivere l'archivio personale iPhone. Prima di attivare iCloud occorrono bootstrap pull-first, quarantena archivi non leggibili, verifica entitlement e test di conflitto/tombstone.

### Verifica e installazione

Build macOS Debug riuscita. Build iOS QA Release riuscita durante le modifiche condivise; 8 test Domain mirati superati. Il runner UI macOS si avvia ma non esegue il test (ripetuto con arresto della sola sessione di test); la prova interattiva resta da completare. La build locale firmata ad hoc è installata in `~/Applications/Poké TrainerLab.app`, avvio e processo verificati; nessuna installazione iPhone.

- Inspector contestuale: `NavigationSplitView` a due colonne + `.inspector(isPresented:)` nativo. Nessuna colonna a destra senza carta selezionata; chiusura esplicita nella toolbar e nello stesso inspector, selezione azzerata solo alla chiusura o cambio destinazione.
- Ricerca: il parser SPM condiviso riconosce codice/sigla + numero esatto (ad es. PAR 183, PAR-183, SV04 0183); verificato su iOS QA con Crustle e riutilizzato nel catalogo/editor desktop.

## iCloud: prima fase, bootstrap in sola lettura

Il target macOS dichiara lo stesso container `iCloud.com.maurosabatino.poketrainerlab`, separatamente dall'App ID iOS e senza App Group iOS. Firma Apple Development e ambiente Development esplicito:

```sh
make mac-cloud-build
# Opt-in diagnostico: apertura dell'anteprima, nessun push.
open -n build/MacNative/Build/Products/Debug/PokeTrainerLabMac.app --args --icloud-readonly-preview
```

`make mac-build` e `make mac-test` mantengono la firma ad hoc e rimuovono l'entitlement cloud **solo per queste build**: il runtime controlla il capability prima di inizializzare CKContainer. La firma reale è obbligatoria per il test cloud.

**Flusso nell'app:** Home → iCloud · Anteprima in sola lettura → Verifica iCloud. Il reader SPM ha solo `availability` e `pull`, senza capability di push. Le pagine CloudKit con errore parziale non vengono considerate snapshot completi. Il confronto valida gli stessi envelope del motore iOS e mostra conteggi aggregati (mazzi, copie, varianti, conflitti, orfani catalogo, tombstone e altri kind). Il report locale `CloudPreview.json` contiene solo aggregati e stato, nessun nome, ID o payload. La copia locale è separata e richiede conferma esplicita: aggiunge mazzi/ownership mancanti, ricontrolla l'esistenza nella scrittura, ignora i tombstone e non sovrascrive i dati esistenti. Non salva last-synced state e non avvia il motore bidirezionale.

**Verifica:** 24 test Swift Testing (bootstrap, CloudSync ed engine) verdi, incluso il caso di correzione timestamp futuro; build Mac con Apple Development riuscita. L'ultima sync dell'iPhone è stata verificata dal solo stato aggregato (nessun dato personale committato). La lettura CloudKit Mac fallisce con `Invalid bundle ID for container` anche con profilo Mac rigenerato; una build di prova con lo stesso bundle ID iOS ha ricevuto lo stesso errore e non è stata adottata. Mac mantiene il proprio App ID. Apple documenta il controllo dell'associazione in [TN3164](https://developer.apple.com/documentation/technotes/tn3164-debugging-the-synchronization-of-nspersistentcloudkitcontainer). Verificare nel Developer Portal: Identifiers → App ID Mac → iCloud → Edit → container esistente; salvare l'associazione corretta, non crearne uno nuovo. I dati iPhone non sono stati modificati.

**Gate per la fase bidirezionale:** autorizzazione server verificata, confronto snapshot con iPhone, import esplicito + verifica di convergenza; test su copie controllate e verifica identità account, conflitti concorrenti, revisioni CloudKit e tombstone, prima di dare all'app Mac qualunque capability di scrittura remota. Nessuna cancellazione o upload automatico in questa beta.

## Parità catalogo e icona Mac (inc. iOS)

- Fonte comune: archivio SPM `PokeTrainerLabData/Catalog` (51.257 righe pubbliche nella revisione corrente). Gli shard pubblici sono versionati, i dati di collezione non lo sono. `scripts/repair-orphan-set-metadata.py --refresh-evidence` recupera soltanto il metadato di set orfani dalla fonte TCGdex; il fallback EN è ammesso solo con codice, sigla, serie e roster dei numeri esattamente corroborati. L'evidenza pubblica pinning è in `scripts/catalog-evidence`; l'esecuzione senza opzioni è offline e idempotente. Il set EX Team Rocket Returns è stato ripristinato da metadato EN verificato (333 righe pubbliche preesistenti, 111 numeri, nessuna nuova carta inventata).
- Entrambe le piattaforme eseguono ora `CatalogSnapshotSeeder.refreshBundledIfNeeded`: revisione salvata nello stesso writer transaction delle aggiunte al catalogo, schema v9. Inserimento additivo, preserva righe live eventualmente più recenti, prezzi, proprietà e mazzi; non resetta il database e disabilita erase-on-schema-change anche in Debug. Un controllo ripetuto a parità di revisione è cheap.
- Le varianti personali Dex non appartengono al JSON pubblico. `DexDerivedPrinting` ricostruisce solo identificatori legacy deterministici formati da ID stampa base + finish codificato UTF-8/hex, quando la stampa esatta esiste. Non assegna maschere foil speculative. Il bootstrap iCloud può prepararle e inserirle atomicamente insieme alla nuova ownership, senza sovrascrivere record locali. Anche il normale repository ownership ricostruisce le identità derivate durante restore.
- `scripts/audit-catalog-parity.py --source-db <snapshot> --target-db <snapshot>` verifica SQLite in sola lettura e confronta identità, conteggi e copertura ownership con aggregati, senza richiedere un LLM.
- Verifica reale: entrambi i target Mac Debug/Release leggono lo stesso container; l'anteprima dopo il merge del catalogo segnala zero varianti cloud non riconciliate. Dati personali non inclusi nel Git. La fase pull-only resta non distruttiva e bidirectional sync resta disabilitata.
- Icona Mac: `swift scripts/generate-mac-app-icon.swift` riproduce le risoluzioni della stessa artwork iOS con margine e ombra nativi macOS. Target `MacAppIcon` specifico, asset iOS intatto. Per l'installazione firmata usare `make mac-cloud-install` (Release di default): controlla l'asset ICNS, la firma e l'icona effettivamente risolta da LaunchServices, non modifica Application Support e conserva la precedente app in una directory ignorata con estensione `.bundle`. Le copie di backup generate dalle vecchie installazioni prive di icona vengono de-registrate e conservate con estensione `.bundle`, evitando duplicati dell'App ID con icone generiche. I prodotti Xcode Debug/Release vengono de-registrati senza eliminarli affinché Spotlight e il Dock risolvano l'app installata. La cache globale di macOS non viene cancellata; ripetere l'installazione della stessa build aggiorna solo la registrazione. Chiudere prima l'app, per non interrompere un editor aperto.


### Cloud ownership identity normalization

The shared Data layer uses the same catalog-proven alias predicate for local ownership, read-only cloud previews, and repair planning. A reconstructed Dex printing can be evaluated as a virtual SQL row against the existing primary, without inserting during preview. Only counters inside one snapshot are summed; devices are compared after projection, never added together. Quantities are preserved per language and a normalization is not a newer user edit. Distinct finish, artwork and functional identity remain distinct.

The explicit **Normalizza alias iCloud** action (also available to a signed Mac QA build via `--icloud-normalize-ownership`) requires identical local/cloud quantities for every affected primary. It creates the canonical record and alias tombstones in one atomic conditional CloudKit operation (maximum 400 writes). Duplicate/malformed snapshots, conflicting quantities, deleted primaries, account changes or concurrent cloud edits stop the operation. Verification pulls the affected records back; repeating a successful repair produces no writes. No decks, profile or other data are uploaded by this action. `--icloud-readonly-preview` remains read-only.

Ordinary sync now binds local state to the CloudKit account, uses the raw pulled snapshot as a precondition for each push, preserves CloudKit change tags and uses `.ifServerRecordUnchanged` instead of unconditional overwrite. Older saved sync state can bind only when at least one prior live payload matches the current account. The iOS engine refuses live catalog-proven aliases until repaired. Mac offers opt-in bidirectional sync for decks and ownership only. Its initial pass requires an exact equal-payload snapshot and performs no upload. Explicit manual sync locks local edits; during automatic sync both shared persistence repositories compare the expected local payload atomically before accepting remote changes. The signed QA entry point `--icloud-enable-sync` runs the same guarded opt-in. Unsupported kinds (profile, deck variants, competition and notes) are kept untouched rather than inferred as deletions. The shared automatic driver now reconciles after durable local changes, app activation and CloudKit notifications (when APNs signing permits), with a 15-second metadata-only incremental fallback and bounded error retry. Manual sync remains available. See [iCloud Sync](../03%20Architecture/iCloud%20Sync.md).

## Studio / Gallery (macOS)

Direzione visiva approvata il 24 dicembre 2026: Studio grafite in modalità scura, Gallery a superfici chiare in modalità chiara, mantenendo i temi e la preferenza di sistema. La galleria adotta superfici semantiche macOS, selezione discreta, bordi solo dove utili, ombre per l'artwork e statistiche reali con indicatore circolare; i controlli mantengono le primitive native. L'inspector resta opzionale, richiudibile e ridimensionabile, con preview foil e sfondo derivato dalla carta. Nessuna modifica alle risorse di catalogo o alle scritture di collezione, prezzi e mazzi.

I gruppi della sidebar sono pulsanti con target esteso alla riga intera, label/value accessibili e chevron di stato; le espansioni restano righe con selezione nativa. Le chiavi di espansione includono lingua e serie per non sovrapporre cataloghi. Il test UI `testSidebarGroupTogglesFromTextAndWhitespace` verifica i clic lontano dal chevron e che la destinazione Home rimanga invariata. Il test esistente verifica selezione, inspector, dettaglio e ritorno. Entrambi sono eseguibili con `make mac-test` in una sessione grafica sbloccata.

Verifica Release del 25 dicembre 2026: 2 test UI superati su Mac arm64 (34,2 s). Apertura set dalla Home con gruppo inizialmente chiuso, compressione del gruppo selezionato senza perdere la galleria, riapertura, inspector, dettaglio sulla stessa identità stampa e ritorno; clic su testo e spazio riga di Internazionale, serie e Pocket. L'apertura dalla Home rivela le due chiavi della sidebar prima di selezionare la destinazione. Gli screenshot XCTest su display secondario hanno fallito indipendentemente dal comportamento dell'app; la verifica funzionale non dipende più dalla cattura e la Home è stata verificata con cattura della sola finestra nativa.
