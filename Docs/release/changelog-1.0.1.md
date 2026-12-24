# Poké TrainerLab 1.0.1 — patch personale (build 4)

## Fix

- **Quaxly SSP 050:** TCGdex assegna quotazioni Cardmarket incompatibili
  con le associazioni regular/reverse e Horizons-stamped. Il record legacy
  attribuiva un minimo di 59,90 € alla normale. I dati pubblici confermano
  l'anomalia, ma non dimostrano l'esatto scambio degli ID; non viene
  inventato un prezzo da 0,02 €. La quotazione ambigua è esclusa con
  l'indicazione «Prezzo non verificato per questa stampa», compresi
  riepilogo, valutazione e storico. CardTrader/TCGplayer e prezzi
  non coinvolti restano utilizzabili. Nessuna cancellazione dello storico
  né migrazione del DB. La guardia circoscritta ha identificato 2 record
  sospetti su 33.227 in QA, non un blocco generalizzato delle varianti.
  [Evidenza e riproduzione](../architecture/cardmarket-printing-safety.md).
- **Artwork variante Horizons:** scansione EN autentica del timbro
  su Quaxly 050/191, associata all'identità della variante con lookup
  exact-variant, non fallback indistinto all'immagine regular.
  Artwork EN esplicitato, regular/reverse invariati. La finitura
  dichiarata da TCGdex deve ancora essere confermata separatamente;
  nessun layer foil inventato, nessun cambio delle copie e degli ID.
  Manifest di catalogo verificato e [procedura di acquisizione ripetibile](../architecture/verified-stamped-artwork.md).
- Il tag v1.0.0 sul main consolidato resta immutato. Questa è la prima
  patch da `fix/exact-variant-pricing`, secondo GitHub Flow.

## Verifica

- 505 Domain, 269 Data, 19 CLI e 273 App: 1.066 test automatici.
  Stesse 32 issue già presenti nella 1.0 definitiva (7/17/8),
  confronto per test/file/molteplicità: nessuna nuova.
- Test mirati prezzi: 23 Data, 7 Domain, 7 audit Python, verdi.
  Test mirati artwork: 10 verdi, manifest e replay idempotenti.
- Nuova stringa prezzi non verificati in tutte e sei le lingue.
  `make verify-l10n-strict` segnala soltanto i problemi preesistenti
  di altre chiavi e placeholder, nessuna lacuna nella nuova chiave.

- Quattro UI test Release verdi sul catalogo QA popolato: mercato/finiture,
  ristampe storiche, prezzo opzionale nella griglia e regressione Quaxly.
  Quest'ultima verifica assenza di 59,90 €, avviso di identità non verificata
  e artwork stampato con etichetta Immagine EN. Le catture del test confermano
  visivamente il logo Horizons e il prezzo TCGplayer distinto da Cardmarket.
