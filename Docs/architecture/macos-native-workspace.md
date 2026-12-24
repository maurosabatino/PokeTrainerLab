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
