# Poké TrainerLab 1.0 — changelog

Personal release 1.0.0 (build 3 in `project.yml`), 24 December 2026.
Build 2 was the earlier personal candidate (commit `4210a7e`); the owner requested
consolidating the definitive release on main after the historical reprint fix.
No App Store or public distribution. [Personal release gate](personal-release-1.0.md).
The known data limitations
are recorded in [the catalog audit](../architecture/catalog-audit-2026-12-24.md),
[artwork follow-up](../architecture/catalog-artwork-remediation-2026-12-24.md)
and [Japanese ingestion gate](../architecture/catalog-ingestion-release-1.0-gate.md).

## Italiano

### Stabilizzazione del 24 dicembre

- Dettaglio carta nativo in push, collezione, ricerca, Pokédex e griglie/binder
  condivisi; finitura distinta dalla ristampa e dall'identità funzionale.
- Mercato con prezzi per finiture realmente disponibili, link ai marketplace,
  storico separato dalla collezione, decoder compatibile con le 1.190 mappe
  prezzi legacy senza migrazione.
- Catalogo locale indicizzato, 51.257 record fisici pubblici IT/JP e 4.723
  digitali Pocket separati. Audit immagini 70.566 verifiche, 99,96% delle
  righe visibili disponibili al checkpoint; due transient poi risolti.
- 263 archetipi nulli integrati attraverso il crosswalk Malie verificato nel
  bundle, senza modificare ID, regole, finiture o copie.
- 144 stampe Allenatore storiche (218 varianti) collegate con evidenza
  bilingue TCG Live: Ultra Ball 18 e Ordini del Capo 13 stampe numerate IT
  nel catalogo presente. [Procedura e limiti](../architecture/historical-trainer-reprints.md).
  Arricchimento a lettura anche per i precedenti null Malie, nel DB
  già installato senza reset, migration o scansione all'avvio.
  Il limite di copie dei mazzi con chiavi di nome storiche resta un tema
  separato; nessun cambiamento silenzioso di quell'identità.
- Restano fuori dalla 1.0 ingestion e immagini con identità o fonte
  non verificata: nessuna carta fittizia, nessun reset, nessuna bonifica
  massiva delle espansioni storiche. Le lacune reali vengono esaminate
  su richiesta nel catalogo utilizzato.

### Funzionalità

- Collezione per stampa con scanner VisionKit a conferma esplicita e
  fallback manuale; import collezione CSV.
- Mazzi: import da testo e URL HTTPS, validazione e legalità di formato
  (Standard/Expanded, ban list importata dall'utente), carte mancanti,
  piano acquisti con budget, export PTCG Live/Limitless.
- Varianti di mazzo immutabili con statistiche per variante (n, intervallo
  di Wilson 95%), confronto A/B, matchup, split primo/secondo.
- Partite da Battle Log PTCG Live con anteprima di conferma, metriche di
  consistency, export statistiche CSV/PDF.
- Pokédex bidirezionale dai `dexId` del catalogo; ricerca carte/espansioni
  con filtri e rilevanza competitiva.
- Meta Limitless Play (Standard, Expanded, GLC) con dimensione campione;
  calendario personale locale con promemoria opt-in; widget Home Screen.
- Backup JSON esportabile/ripristinabile, sincronizzazione iCloud opt-in,
  AI coaching opzionale con chiave Gemini personale (Keychain, payload
  aggregato anonimizzato mostrato prima dell'invio).
- Guida e FAQ in app, 6 lingue, temi Studio/Album/Arena, accessibilità
  VoiceOver/Dynamic Type/contrasto AA (verifica su dispositivo pendente).

## English

- Per-printing collection with confirmation-first VisionKit scanner and
  manual fallback; CSV collection import.
- Decks: text and HTTPS URL import, format legality (Standard/Expanded,
  user-imported ban list), missing cards, budgeted purchase plan,
  PTCG Live/Limitless export.
- Immutable deck variants with per-variant statistics (n, Wilson 95%
  interval), A/B comparison, matchups, play/draw split.
- Matches from PTCG Live battle logs with confirmation preview,
  consistency metrics, CSV/PDF statistics export.
- Bidirectional Pokédex from catalog `dexId`s; card/expansion search with
  filters and competitive relevance.
- Limitless Play meta (Standard, Expanded, GLC) with sample size; local
  personal calendar with opt-in reminders; Home Screen widget.
- Exportable/restorable JSON backup, opt-in iCloud sync, optional AI
  coaching with your own Gemini key (Keychain, aggregated anonymized
  payload shown before sending).
- In-app guide & FAQ, 6 languages, Studio/Album/Arena themes,
  VoiceOver/Dynamic Type/AA contrast accessibility (device check pending).
