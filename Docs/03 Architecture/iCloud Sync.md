# iCloud sync (8.1) — stato: bloccato, non attivo

**Nessun dato viene sincronizzato o caricato su iCloud oggi.** Questo
documento dichiara il blocco e cosa serve per sbloccarlo, invece di
spedire codice CloudKit non verificabile in questo ambiente.

## Cosa esiste

- Astrazione di dominio `UserDataSyncProvider` + `SyncRecordEnvelope`
  (kind, recordID, `updatedAt`, tombstone `deletedAt`, payload) in
  `PokeTrainerLabDomain/Models/Sync/UserDataSync.swift`.
- `SyncConflictResolver`: merge last-writer-wins deterministico
  (timestamp → tombstone → payload), con test di dominio.
- `NoOpCloudSyncProvider` nel package Data (preesistente): disponibilità
  sempre falsa, nessuna scrittura. Non è collegato all'app.
- Backup/restore manuale JSON in Impostazioni (8.2): è l'unica protezione
  dei dati utente finché sync non esiste.

## Perché non è attivo

1. **Entitlements CloudKit non verificati.** Servono capability iCloud +
   container `iCloud.com.maurosabatino.poketrainerlab` su entrambi gli
   App ID, registrati nel portale Apple Developer e provati con firma
   reale su Mac/dispositivo. Dichiararli alla cieca rischia di rompere
   la firma dell'app (lo stesso vale per l'App Group del widget, 8.4:
   dichiarato in `project.yml`/entitlements, da verificare su Mac).
2. **`card_ownership.updated_at` manca.** Lo schema GRDB v1 non ha la
   colonna: senza timestamp per riga il merge ownership non è possibile.
   Aggiungerla è la migrazione schema v2 già dichiarata in assessment
   P1.8 (`Docs/agents/grdb-schema.md`): va fatta come migrazione vera,
   con test di upgrade da v1 popolata, non come colonna drive-by.
   Mazzi/partite/note vivono in archivi JSON file-backed e hanno già
   timestamp propri o di envelope, ma vanno comunque allineati al
   formato `SyncRecordEnvelope`.
3. **Semantica da decidere prima del codice**: account assente/cambiato,
   primo sync con dati su due dispositivi, quota, conflitti su liste
   mazzo (varianti immutabili aiutano), cancellazioni (tombstone già
   modellate), migrazione dal backup JSON.

## Sequenza per sbloccarlo (su Mac)

1. Registrare App Group + container iCloud nel portale; verificare firma
   di app e widget su dispositivo.
2. Migrazione GRDB v2: `card_ownership.updated_at` + stamp su ogni
   scrittura ownership (incluso import CSV), test upgrade v1→v2.
3. Provider CloudKit dietro `UserDataSyncProvider`, con
   `SyncConflictResolver` come unica regola di merge e UI di stato
   onesta (disponibile / non disponibile + motivo).
4. Prova su due dispositivi con account reale prima di dichiarare 8.1
   disponibile in roadmap.
