# iCloud sync (8.1) — opt-in, da verificare su Mac/dispositivo

**Nessun dato viene caricato finché l'utente non attiva il toggle
"Sincronizza con iCloud" in Impostazioni.** A toggle spento il provider
CloudKit non viene mai interrogato: l'app funziona identica senza
entitlement, senza account iCloud e offline. A toggle acceso senza account
o con container non utilizzabile, la sincronizzazione resta spenta e
Impostazioni mostra il motivo (account assente / limitato / container non
disponibile / stato non determinabile), mai un falso "sincronizzato".

Stato di verifica: **codice scritto e testato staticamente, mai compilato
né provato con firma reale** (nessuna toolchain Swift in questo ambiente).
Prima di dichiarare 8.1 disponibile servono i passi portale + prova su due
dispositivi qui sotto.

## Cosa sincronizza

Record per entità nel database privato CloudKit dell'utente, zona custom
`PTLUserData`, tipo record `PTLSyncRecord` (campi `kind`, `recordID`,
`updatedAt`, `deletedAt`, `payload` JSON deterministico):

- mazzi (`deck`), varianti (`deckVariant`), note mazzo (`deckNote`, una per
  mazzo), partite (`match`), valutazioni matchup (`matchupAssessment`),
  collezione (`ownership`), profilo (`profile`).
- Il backup competizione non è un record a sé: il suo contenuto sincronizza
  come partite/varianti/valutazioni. Il backup manuale JSON (8.2) resta
  disponibile e indipendente.
- Il catalogo carte non sincronizza: è pubblico e riscaricabile.

Architettura: `UserDataSyncProvider`/`SyncRecordEnvelope`/
`SyncConflictResolver` nel Domain; `CloudKitUserDataSyncProvider` (CKContainer
privato `iCloud.com.maurosabatino.poketrainerlab`) e
`UserDataSyncEngineImpl` nel package Data; toggle/stato in
`Features/Settings/CloudSyncSection.swift`. Nessuna closure per
parametrizzare logica: dipendenze e clock sono tipi (`UserDataSyncRepositories`,
`UserDataSyncClock`).

## Regole di merge e timestamp

- Unica regola: `SyncConflictResolver`, last-writer-wins deterministico
  (timestamp → tombstone → payload). Le cancellazioni sono tombstone
  (record con `deletedAt`), mai delete CloudKit.
- `card_ownership.updated_at` esiste da schema GRDB **v2**: migrazione vera
  da v1, backfill a epoch (età sconosciuta = perde contro qualsiasi modifica
  reale, invece di sembrare appena modificata sul dispositivo che migra per
  ultimo), indice `card_ownership_updated_at`. Ogni scrittura ownership
  stampa `updated_at` (save repository; import CSV solo se il conteggio
  cambia; apply da sync conserva il timestamp remoto).
- Entità senza timestamp proprio (mazzo, profilo) e ownership migrata da v1:
  età sconosciuta. Contro un record cloud perdono; se il cloud non ha il
  record vengono caricati con timestamp di prima sincronizzazione.
  **Consiglio operativo: attivare prima sul dispositivo principale**, poi
  sugli altri: i record solo locali degli altri dispositivi si uniscono
  (union), i conflitti sullo stesso id risolvono last-writer-wins.
- Modifiche e cancellazioni locali si rilevano dallo stato last-synced
  (hash payload + id presenti, in UserDefaults sul dispositivo): un record
  sincronizzato e poi cancellato qui diventa tombstone alla sync successiva.
  Una cancellazione fatta prima della prima sync non è conoscibile: il
  record cloud ricompare (semantica last-writer-wins dichiarata).
- Pull completo della zona a ogni sync (dataset personale, piccolo);
  push solo dei record che differiscono dal cloud, a blocchi da 400.
- Quando sincronizza: all'attivazione del toggle, con "Sincronizza ora",
  all'apertura/ritorno in primo piano e dopo le scritture locali persistite
  (debounce di un secondo). Il Mac controlla anche mentre la finestra è
  aperta. Su iPhone si tenta un ultimo passaggio quando entra in background.
  Un push CloudKit silenzioso, ove la firma APNs lo consenta, è un segnale
  di riconciliazione, non un payload da applicare. Il fallback controlla
  ogni 15 secondi i soli metadati della zona con change token in memoria,
  si riconcilia completamente quando cambia qualcosa e almeno ogni cinque
  minuti mentre l'app è attiva. In caso di errore il retry ha backoff
  fino a 120 secondi. Nessun aggiornamento catalogo è coinvolto.
- Disattivare il toggle ferma le sync future e non cancella nulla, né locale
  né in iCloud. Se cambia l'account iCloud il motore si blocca prima di
  leggere o scrivere i record del nuovo account; anche la probe incrementale
  è vincolata all'identità salvata. Occorre un ripristino esplicito.
  Disattivare **durante** una sync la interrompe (generation token): niente
  push né avanzamento dello stato dopo l'opt-out; un batch già in volo può
  atterrare in locale e un push già in volo può caricare, ma lo stato non
  viene avanzato e la sync successiva ri-merge in modo idempotente.
- Kind con repository indisponibile (archivio non apribile, fallback mazzi
  in-memory, database quarantinato/ricreato): escluso dalla sync — record
  remoti non applicati, nessuna tombstone dall'assenza locale, voci di
  stato last-synced preservate. Un repository che fallisce durante la sync
  abortisce il pass e marca il kind "suspect" nello stato persistito: finché
  è suspect, l'assenza locale non genera tombstone (un archivio recuperato
  vuoto dopo corruzione non cancella la copia cloud) ma i record remoti
  vengono applicati, così iCloud può ripopolare l'archivio perso.
- Ogni envelope remoto è validato prima di merge/apply: id payload ==
  recordID, quantità e lunghezze entro i limiti del restore backup,
  timestamp futuri (envelope ed entità) clampati a `now`. Un record
  invalido è isolato: non applicato, non sovrascritto in cloud, non blocca
  gli altri. Una nota il cui mazzo non esisterà in locale è isolata allo
  stesso modo (mai tombstone per lei; una modifica locale orfana viene
  comunque caricata in cloud).
- Un errore di salvataggio dello stato di sync è propagato come sync
  fallita, mai riportato come successo.

## Passi portale Apple (da fare su Mac, una volta)

1. Developer portal → Certificates, Identifiers & Profiles → Identifiers →
   App ID `com.maurosabatino.poketrainerlab`: abilitare **iCloud** con
   CloudKit e **App Groups** (già dichiarato per il widget).
2. iCloud Containers: creare/associare `iCloud.com.maurosabatino.poketrainerlab`
   all'App ID. App Group `group.com.maurosabatino.poketrainerlab` associato
   a entrambi gli App ID (app + widget). Il widget **non** ha entitlement
   CloudKit, di proposito.
3. `make generate`, build su dispositivo reale con firma automatica:
   verificare che Xcode registri capability e provisioning senza errori.
   Se la firma fallisce sugli entitlement, il problema è al passo 1–2, non
   nel codice: non rimuovere gli entitlement per "farlo partire".
4. CloudKit Dashboard → container → schema: dopo la prima sync da una build
   Development, il tipo `PTLSyncRecord` viene creato in ambiente
   Development. **Prima di una build TestFlight/App Store, deployare lo
   schema in Production** dalla Dashboard, altrimenti la sync in produzione
   fallisce (errore mostrato in Impostazioni, dati locali intatti).
5. Prova su due dispositivi con lo stesso account: attiva sul principale,
   verifica "Ultima sincronizzazione", attiva sul secondo, modifica una
   copia in collezione e un mazzo su entrambi, cancella una partita su uno,
   sincronizza entrambi e verifica convergenza e tombstone.
6. Prova negativa: dispositivo senza account iCloud (o account uscito):
   toggle → messaggio "nessun account", app funzionante, nessun crash.

## Rischi dichiarati

- **Firma/entitlement non verificati**: è il rischio principale. Gli
  entitlement sono dichiarati in `Resources/PokeTrainerLab.entitlements` e
  commentati in `project.yml`, ma registrazione portale e firma reale
  possono fallire finché i passi sopra non sono fatti.
- API CloudKit operation-based (`CKFetchRecordZoneChangesOperation` ecc.)
  scritte senza compilatore: possibili aggiustamenti di firma API al primo
  build su Mac.
- Payload in campo `Data` CloudKit: limite 1 MB per record. Una partita con
  battle log molto lungo o un mazzo enorme potrebbero superarlo; in quel
  caso la sync fallisce con errore visibile e i dati locali restano. Asset
  CloudKit è l'evoluzione se mai servisse.
- Clock skew tra dispositivi: last-writer-wins usa gli orologi locali.
- Build DEBUG: `eraseDatabaseOnSchemaChange` (preesistente) può azzerare il
  DB locale al primo avvio con schema v2 in DEBUG. In release la migrazione
  v1→v2 conserva i dati (test di upgrade con DB v1 popolata).
- Quota iCloud piena / rete assente: sync fallita con messaggio, retry
  manuale; nessun dato locale perso.

### Notifiche push e verifica della firma

Il profilo di sviluppo deve contenere rispettivamente `aps-environment`
(iOS) o `com.apple.developer.aps-environment` (macOS). I profili attuali
non includono la capability Push Notifications: le build standard
mantengono quindi le entitlement valide e il controllo incrementale
automatico. Dopo aver abilitato la capability negli App ID e aggiornato i
profili in Xcode, eseguire `make release-push` e `make mac-cloud-push-build`.
Le entitlement alternative sono versionate e selezionate per il solo target
app (non il widget). Il delegate registra la subscription privata
`PTLUserDataChanges-v1` dopo la registrazione APNs e un opt-in con
sincronizzazione riuscita. Il fallback resta attivo anche con push:
la consegna delle notifiche silenziose è best effort, non una garanzia
di aggiornamento istantaneo o a dispositivo spento.

Verifiche ripetibili: `swift test --package-path PokeTrainerLabData --filter
'AutomaticUserDataSyncTests|UserDataSyncEngineTests|CloudSyncTests|OwnershipAliasNormalizationTests|UserDataReadOnlyBootstrapTests'`.
I test non contattano CloudKit reale e usano database in memoria.

Il reset del database locale sospende preventivamente la sincronizzazione e protegge il kind ownership dalle tombstone. Dopo un reset, riattivare la sincronizzazione per recuperare la collezione cloud. Gli editor dei mazzi usano una scrittura condizionale sullo snapshot originale: un mazzo modificato o eliminato dall’altro dispositivo non viene sovrascritto o ricreato da un editor obsoleto.
