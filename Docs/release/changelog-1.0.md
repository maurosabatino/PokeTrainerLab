# Poké TrainerLab 1.0 — changelog

First public release candidate (version 1.0.0, build 1 in `project.yml`;
final version confirmation is Mauro's before upload).

## Italiano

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
