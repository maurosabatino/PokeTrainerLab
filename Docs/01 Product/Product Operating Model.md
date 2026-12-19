# Product Operating Model — Poké TrainerLab

## Visione

L'app iOS di riferimento per il giocatore competitivo di Pokémon TCG: costruisce mazzi, verifica la legalità, analizza la consistenza, studia il meta dei grandi tornei e — grazie all'AI — offre coaching sulla strategia, il sequencing e i matchup difficili. Con lo storico delle partite da PTCG Live, traccia la crescita del giocatore nel tempo.

---

## Problema

Il giocatore competitivo oggi usa almeno cinque strumenti separati:

| Bisogno | Strumento attuale | Problema |
|---|---|---|
| Trovare una decklist | Limitless / RK9 (browser) | Non sa quante carte ha già |
| Verificare legalità | Regolamento + memoria | Nessun controllo automatico |
| Capire il meta | Limitless meta page | Non integrato col proprio mazzo |
| Strategie e sequencing | YouTube, Discord, amici | Informazioni sparse e non strutturate |
| Storico partite | Memoria o foglio | Nessuna analisi strutturata |

Nessuno strumento integra **l'inventario fisico**, **il meta competitivo** e **l'AI coaching** in un'unica app nativa.

---

## Persona primaria

**Il giocatore competitivo serio** — partecipa a tornei regionali e City League, segue RK9 e Limitless per i risultati, conosce il meta, usa PTCG Live per praticare. Non è un collezionista: le carte le compra per giocarle. Vuole migliorare come player, non solo organizzare carte.

---

## Principi prodotto

1. **Il mazzo è l'unità fondamentale** — ogni feature parte dal mazzo, non dalla collezione.
2. **Inventory-aware** — l'app sa cosa possiedi: "ti mancano 2x Dragapult-ex" non "questo mazzo usa 2x Dragapult-ex".
3. **Competitive-correct** — conosce le regole del formato (Standard/Expanded), ACE SPEC, Radiant, Regulation Mark.
4. **AI-powered coaching** — usa l'AI per rispondere a domande che richiederebbero ore di ricerca: strategie, sequencing, tech per il meta corrente.
5. **Zero attrito** — importare una decklist da Limitless è un copia-incolla. Registrare una partita è tre tap.
6. **Offline-capable** — funziona in cache. La connessione è un bonus.

---

## Architettura informativa

```
TabBar
├── Home        — dashboard competitivo: mazzi attivi, meta snapshot, azioni rapide
├── Mazzi       — lista mazzi → dettaglio → builder / import / analisi / coaching AI
├── Meta        — tornei RK9/Limitless, archetypes, matchup matrix
├── Cerca       — ricerca cross-expansion con filtri formato e ruolo
└── Collezione  — inventario fisico al servizio del deckbuilding
```

---

## Scope v1 (già implementato)

| Area | Stato |
|---|---|
| Domain models + use cases | ✅ |
| Malie API + cache + mappers | ✅ |
| Ownership persistence | ✅ |
| Collection: set list → espansione → carta | ✅ |
| Deck import PTCGL + formato italiano | ✅ |
| Deck validation: 60 carte, copy limits, ACE SPEC, Radiant | ✅ |
| Deck detail con carte non risolte | ✅ |
| Search cross-expansion con filtri | ✅ |
| Test coverage Domain/Data | ✅ |

---

## Out of scope (per ora)

- Analisi di portafoglio/speculazione (il ledger personale e lo storico prezzi sono invece in roadmap v1.1)
- Social e community (prestiti di carte tra giocatori in roadmap v1.3)
- Bracket ufficiali e integrazione con sistemi di pairing esterni (la modalità torneo personale è in roadmap v1.3)
- Android

---

## Definition of Done

- Build pulita, zero errori SwiftLint error-level
- Test di unità per la logica di dominio coinvolta
- UI testata manualmente su simulatore
- Nessuna regressione nei test esistenti

---

## Roadmap

Stato sul codice di `main` (milestone v0.2–v0.8 mergiate) più la PR #14 su `feature/deck-variants`, non ancora mergiata. **La PR #14 compila sul Mac di Mauro** (2026-12-18, head `b200748` con il suo commit "Fix iOS build and consolidate CardTrader Zero integration"). Compilazione riuscita non equivale a verifica completa: **`make lint` a zero warning e test verdi non sono ancora confermati**, e restano le verifiche funzionali su Mac, quelle su dispositivo reale (scanner, widget, iCloud, AI/CardTrader con chiavi reali) e l'eventuale lavoro nel portale Apple Developer per App Group/CloudKit. Prima del merge va inoltre rimossa la vecchia cartella `DesignSystem/` con `git rm -r DesignSystem` (fuori da ogni target, accanto al package SPM). Le voci "da verificare" sotto indicano quindi verifica funzionale/device, non più compilazione. I numeri indicano i milestone già concordati e il backlog raccoglie le idee senza una versione assegnata.

Blocchi PR #14 (2026-12-17/18), compilati sul Mac di Mauro e da verificare funzionalmente come sopra: **Studio pulito** (token, temi, floating tab bar, test di contrasto AA), **scanner VisionKit** (solo dispositivo reale), **`updated_at` + iCloud opt-in** (portale Apple + due dispositivi), **ban list a import manuale validato** (nessuna fonte automatica), **AI coaching v0.6 BYOK Gemini free** (chiave gratuita dell'utente, prova con chiave reale) e **Pokédex bidirezionale** (popolato dopo un resync del catalogo), **release readiness** (privacy/disclaimer, metadati App Store, TestFlight checklist, 1.0.0), **accessibilità** (VoiceOver/Dynamic Type/contrasto/reduce motion/haptics, audit statico), **performance** (signpost Instruments, indici GRDB schema v3, nessuna misura su device), **robustezza dati** (archivi JSON resilienti con backup/quarantena, backup pre-migrazione, fuzz import), **UX polish** (CardDetail unificato Studio pulito, stati condivisi `PTLStateView`, stringhe residue localizzate), **localizzazione QA** (`tools/verify-l10n.sh` strict, glossario TCG 6 lingue) e **feature nuove** (confronto varianti A/B descrittivo, piano acquisti con budget e link marketplace, calendario personale leghe/tornei con promemoria opt-in, export statistiche CSV/PDF).

### Già disponibile

- Collezione per espansione con aggiornamento delle quantità e import CSV con risoluzione di carte e varianti.
- Download offline di dati e immagini con avanzamento, pausa e ripresa.
- Prezzi TCGdex di Cardmarket e TCGplayer nel dettaglio carta, utili per valutare acquisti e scambi.
- Temi Studio ("Studio pulito", default), Album e Arena: token semantici, floating tab bar e test di contrasto AA — in PR #14, da verificare su Mac (resa reale, Dynamic Type, VoiceOver).
- Import decklist, confronto con il posseduto, selezione del formato e copia della lista negli appunti.

---

### v0.2 — "Il mazzo al centro"
*L'app risponde alla domanda: "Posso giocare questo mazzo al prossimo torneo?"*

| # | Feature | Valore competitivo | Complessità |
|---|---|---|---|
| 2.1 | **Gap analysis** · Disponibile — per ogni carta nel mazzo, quante copie possiedi vs quante ne servono. Sommario "47/60 possedute". | Sai esattamente cosa comprare | Bassa — usa ownership + deck esistenti |
| 2.2 | **Validazione del formato** · Disponibile con copertura parziale — legalità tri-state (legale/illegale/non verificabile) condivisa da validazione, rotazione e filtro Search: Standard per Regulation Mark, Expanded anche per era del set (Black & White in poi legale, set precedenti illegali) e ban list importata dall'utente (vedi backlog: nessuna fonte automatica affidabile, import JSON validato, l'app non spedisce nessuna lista). Limiti dichiarati: stampe senza mark in Standard segnalate perché non verificabili dalla sola stampa, mark futuri non ancora elencati restano non verificabili finché le liste non si aggiornano alla rotazione. | Niente brutte sorprese all'arbitro | Media — Regulation Mark è già nel modello |
| 2.3 | **Export mazzo** · Disponibile — copia negli appunti in formato PTCG Live (con totale) o Limitless (stesso layout a sezioni accettato dalla submission Limitless), con abbreviazione ufficiale del set. Limite: i nomi carta sono quelli del catalogo nella lingua scelta; PTCG Live/Limitless risolvono Allenatore/Energia per nome inglese, quindi con catalogo localizzato contano codice set e numero. | Condividi o incolla su PTCG Live | Bassa |
| 2.4 | **Home dashboard competitivo** · Disponibile — mazzo attivo con badge di validazione, carte mancanti, collezione e azioni rapide. La riga statistiche mostra record reale e win rate del mazzo in evidenza (4.2); la riga meta mostra archetipo top, quota ed evento più recente Limitless con standings pubblicate, e apre lo snapshot completo 30 giorni (5.3). | Panoramica immediata all'avvio | Media |
| 2.5 | **Stampe alternative in deck detail** · Disponibile — per ogni carta, mostra le altre versioni che possiedi (stesso `deckLimitID`, stampa diversa) con le copie possedute; energie base escluse. | "Ho il Supporter in MEG, posso usarlo?" | Bassa — usa `deckLimitID` già esistente |
| 2.6 | **"Carte da acquistare"** · Disponibile — lista aggregata e deduplicata delle carte mancanti su tutti i mazzi (massimo richiesto per `deckLimitID`, non somma), con copia e condivisione della lista. | Una sola lista per il negozio | Bassa |
| 2.7 | **Mazzi nel dettaglio carta** · Disponibile — mostra i mazzi che usano la carta, comprese le stampe giocabili equivalenti, con accesso al dettaglio del mazzo. | Capisci subito dove ti serve una carta | Bassa |

---

### v0.3 — "Analisi e consistenza"
*L'app aiuta a costruire mazzi migliori, non solo a registrarli.*

| # | Feature | Valore competitivo | Complessità |
|---|---|---|---|
| 3.1 | **Probability calculator** · Disponibile — probabilità di avere una carta specifica nella mano iniziale o al turno N, distribuzione ipergeometrica. | "Con 4 Poffin ho circa il 40% di aprirlo in mano iniziale" | Media — solo matematica, nessuna dipendenza esterna |
| 3.2 | **Hand simulator** · Disponibile — pesca 7 carte casuali rispettando le quantità del mazzo. Riesegui con un tap. | Testa la consistenza senza aprire il raccoglitore | Bassa |
| 3.3 | **Deck builder manuale** · Disponibile — aggiungi/rimuovi carte da `DeckDetailView` cercando dal catalogo. Aggiorna quantità inline. | Costruisce mazzi da zero senza import | Media |
| 3.4 | **Filtro Regulation Mark in Search** · Disponibile — filtra per Standard-only, Expanded, o tutti (default). Legalità basata sul Regulation Mark (`ResolveCardFormatLegalityUseCase`, condivisa con validazione mazzo e rotazione); carte senza mark o con mark sconosciuto restano visibili solo in "tutti", ban list importata dall'utente applicata anche qui. | Cerca solo carte del tuo formato | Bassa — Regulation Mark è già nel modello |

---

### v0.4 — "Match tracker manuale"
*Registra le partite, studia i pattern.*

Dal dettaglio mazzo, **Partite e matchup** raccoglie storico, statistiche e valutazioni. L’archivio è locale.

| # | Feature | Valore competitivo | Complessità |
|---|---|---|---|
| 4.1 | **Match tracker** · Disponibile — registra, modifica ed elimina partite per mazzo e variante della lista (snapshot immutabile, proposta di nuova variante al cambio lista), con esito, archetipo, evento, formato, data, primo/secondo e note. | Capisce se un mazzo funziona davvero | Media |
| 4.2 | **Statistiche mazzo** · Disponibile — vittorie, sconfitte, pareggi e percentuale (un pareggio vale mezza vittoria) per variante, mazzo e totale, con n, intervallo di Wilson, avviso campione piccolo, split primo/secondo e matchup per archetipo. | Decide quale mazzo portare al prossimo regionale | Media — dipende da 4.1 |
| 4.3 | **Matchup matrix** · Disponibile — una valutazione manuale su cinque livelli e note per archetipo avversario, per mazzo. | Prepara le linee di gioco e decide quale mazzo portare | Bassa — solo struttura dati + UI |
| 4.4 | **Deck notes** · Disponibile — titolo facoltativo e testo libero nel dettaglio mazzo, salvati offline. Svuotare entrambi i campi e salvare elimina la nota. | Il proprio "playbook" sempre in tasca | Bassa |
| 4.5 | **Rotation alert** · Disponibile come previsione — badge sulle carte con la marca Standard più vecchia, salvo ristampe equivalenti con marca successiva nel catalogo locale. | Pianifica le sostituzioni con anticipo | Media — richiede dati di rotazione |

---

### v0.5 — "Meta intelligence"
*L'app sa cosa sta girando nei tornei. Il tuo mazzo si confronta col mondo reale.*

| # | Feature | Valore competitivo | Complessità | Note tecniche |
|---|---|---|---|---|
| 5.1 | **Tournament browser** · Parziale — tornei Limitless Play in Standard, Expanded e Gym Leader Challenge (formati verificati sull'endpoint pubblico `/games` il 2026-12-16; per PTCG non esiste un formato Limited), con selezione del formato, data, top 8, classifica completa e liste pubblicate. Collegamenti al circuito dal vivo su Limitless e al sito RK9 (solo link, nessuna estrazione). | Consulta i risultati pubblicati | API pubblica Limitless Play |
| 5.2 | **Import decklist da torneo** · Disponibile per le liste pubblicate su Limitless Play — anteprima e salvataggio in Mazzi, con le righe non risolte conservate. | Import diretto senza copia-incolla | Usa il risolutore del catalogo locale |
| 5.3 | **Meta snapshot** · Disponibile per formato (Standard, Expanded, GLC) su un campione degli ultimi 30 giorni — presenza e percentuale di vittoria per archetipo. Campioni Expanded/GLC possono essere piccoli: il conteggio eventi/giocatori resta visibile. | Confronta gli archetipi più frequenti nel campione | Fino a 12 eventi tra i 100 più recenti |
| 5.4 | **Confronto vs meta** · Disponibile — distribuzione delle valutazioni della matrice del mazzo, pesata per presenza nel campione. | Mostra matchup sfavorevoli e quota senza valutazione | Abbinamento per nome dell’archetipo |

Il [database dei tornei dal vivo di Limitless](https://limitlesstcg.com/tournaments) e [Limitless Labs](https://labs.limitlesstcg.com/) sono separati dall’[API pubblica di Limitless Play](https://docs.limitlesstcg.com/developer/tournaments.html). Per RK9 l’app apre il sito, con import manuale da testo quando la lista è disponibile. I [termini RK9](https://www.rk9.gg/terms#53-prohibited-uses) vietano l’estrazione automatizzata. L’API Play è consultata direttamente con cache in memoria e pausa su HTTP 429.

---

### v0.6 — "AI Coaching" · parziale, BYOK Gemini free (PR #14, da verificare su Mac/dispositivo)
*Riattivato senza costi per lo sviluppatore: opt-in spento di default, l'utente crea da sé una chiave gratuita Google AI Studio e la incolla in Impostazioni (solo Portachiavi del dispositivo). Modello default `gemini-3.5-flash-lite`, modificabile; disponibilità e limiti free li decide Google. Coaching per mazzo da aggregati anonimizzati, con anteprima del payload esatto e consenso per singola richiesta; risultato non persistito. Dettagli e privacy in `Docs/architecture/ai-coaching.md`. Da verificare: lint/test e prova con chiave reale gratuita.*

| # | Feature | Valore competitivo | Complessità | Note tecniche |
|---|---|---|---|---|
| 6.1 | **Deck strategy guide** · Parziale (un'unica risposta di coaching per mazzo, non una guida separata) — per un mazzo importato, genera automaticamente: win condition, setup ideale al T1/T2, risorse chiave. | "Con questo mazzo vuoi setup Dragapult in 2 turni, il pivot è Munkidori" | Alta | Provider BYOK + aggregati anonimizzati |
| 6.2 | **Sequencing coach** · Parziale (nella stessa risposta, dai soli aggregati locali: nessun `CompetitiveTag` inviato) — dato il mazzo, suggerisce le linee di gioco prioritarie in base ai competitive tag delle carte (draw support, energy acceleration, switching). | Aiuta il player a non perdere per errori di sequencing | Alta | Provider BYOK + aggregati anonimizzati |
| 6.3 | **Tech suggestions** · Parziale (meta pubblico opzionale nel payload, su consenso) — in base al meta corrente (v0.5) e agli autoloss (4.3), suggerisce slot tech per migliorare matchup specifici. | "Considera 1x Cancella Allenatore contro i mazzi con Stadio dominante" | Alta | Provider BYOK + meta pubblico opzionale |
| 6.4 | **Matchup analysis AI** · Parziale (matchup aggregati nel payload, non analisi dedicata per coppia) — per una coppia mazzo vs archetype, genera analisi testuale: chi ha il piano A, chi ha il vantaggio a premi bassi, come si gestisce la board. | Studia un matchup in 30 secondi invece di 30 minuti su YouTube | Alta | Provider BYOK + meta pubblico opzionale |
| 6.5 | **Local knowledge base** · Non implementata — file markdown/JSON bundlati nell'app con meta report, spiegazioni degli archetype principali, regole del formato. Usati come contesto aggiuntivo per l'AI. Aggiornati con ogni versione app. | L'AI conosce il meta senza connessione per la KB | Media | File bundlati + RAG semplice |

Il piano originale proponeva Claude API a carico dello sviluppatore; la scelta fatta è BYOK gratuito (astrazione provider tipizzata, Gemini per primo), così nessun costo è imposto a sviluppatore o utente finché l'utente resta nel livello gratuito della propria chiave — sul free tier Google può usare contenuti e risposte per migliorare i prodotti, dichiarato in UI. La base di conoscenza locale (6.5) resta un'idea non implementata.

---

### v0.7 — "Player history da PTCG Live"
*Il loop di feedback più potente: analizza ogni partita che hai giocato.*

| # | Feature | Valore competitivo | Complessità | Note tecniche |
|---|---|---|---|---|
| 7.1 | **Import log PTCG Live** · Parziale — incolla il Battle Log nella partita del tracker: anteprima di conferma obbligatoria con esito/primo-secondo/premi estratti (proposte, mai applicate in silenzio), avvisi per log troncato o righe non riconosciute, deduplica per hash del log e proposta di variante dalle carte giocate. Parser per l'esportazione inglese; fixture sintetiche dichiarate finché non arrivano log reali anonimizzati. | Storico oggettivo di ogni partita, non soggettivo | Molto alta — da investigare formato log |
| 7.2 | **Turn-by-turn analysis** · Parziale — cronologia raggruppata per turno e giocatore (anche header senza numero delle esportazioni recenti), più metriche di setup per giocatore: Pokémon attivo e panchina al setup, mulligan, chi ha iniziato, premi e turno del primo premio. Solo ciò che il log dichiara: campi assenti restano vuoti. | Identifica pattern: "perdi quasi sempre quando non apri con Poffin" | Alta — dipende da 7.1 |
| 7.3 | **Consistency analytics** · Parziale — aggregati per variante dai Battle Log registrati: tasso di mulligan, panchina al setup (e solo-attivo come proxy dichiarato, non "dead hand": dal log non è osservabile), primo premio, premi medi presi/concessi, turni medi, record per Pokémon di apertura. Ogni percentuale con il suo n; partite senza log o non identificabili conteggiate come escluse. | Valida o smentisce l'intuizione sulla consistenza del mazzo | Alta — dipende da 7.1 |
| 7.4 | **AI game review** · Non implementata, pianificata in v1.2 (Testing lab) — il coaching v0.6 non riceve Battle Log grezzi (solo aggregati anonimizzati); la review per partita va progettata con consenso dedicato sul log. | "Al turno 3 avevi una linea di gioco migliore con X" | Molto alta — dipende da 7.1 + v0.6 |
| 7.5 | **Player profile** · Disponibile — storico dal tracker con risultati per mazzo, formato ed evento e grafico mensile, accessibile dalla Home. | Vede la propria curva di miglioramento | Media — dipende da 4.1 + 7.1 |

> **Note tecniche per v0.7:**
> - **PTCG Live log format**: il client espone un [export dalla schermata dei risultati](https://community.pokemon.com/en-us/discussion/9496/letter-to-the-community-feb-20-2024). Il testo copiato può essere incollato nel tracker.
> - Il tracker resta la fonte per esito, mazzo e formato. Il registro conserva anche il testo non riconosciuto quando l’esportazione è in un’altra lingua.

---

### v0.8 — "Sync & condivisione"

| # | Feature | Complessità |
|---|---|---|
| 8.1 | **iCloud sync** · Disponibile opt-in in PR #14, da verificare su Mac/portale/dispositivi — schema GRDB v2 con `card_ownership.updated_at`, provider CloudKit reale (container privato, zona `PTLUserData`, tombstone, merge last-writer-wins deterministico), toggle in Impostazioni con stato onesto. **Nessun upload e nessuna query CloudKit finché il toggle è spento.** Restano: registrazione container/entitlements nel portale Apple, deploy schema Production, prova su due dispositivi. Dettagli in `Docs/03 Architecture/iCloud Sync.md`. | Alta |
| 8.2 | **Export/import backup** · Disponibile — JSON con mazzi, note, profilo, collezione, partite, Battle Log e valutazioni matchup. Il ripristino unisce i dati e supporta i backup v1 | Bassa |
| 8.3 | **Condividi mazzo** · Disponibile — decklist, carte mancanti e risultati registrati quando presenti | Bassa |
| 8.4 | **Widget** · Disponibile in PR #14, da verificare su Mac/dispositivo — target WidgetKit in `project.yml` (small/medium), mazzo attivo + record reale W–L–T e prossima lega dal calendario personale se l'utente ha registrato un evento futuro (o da una partita futura con nome evento); nessuna data inventata. Snapshot via App Group `group.com.maurosabatino.poketrainerlab` dichiarato in entrambi gli entitlements: registrazione nel portale Apple e firma reale da verificare su Mac/dispositivo, altrimenti il widget resta nello stato vuoto. | Media |

---

### Roadmap vNext — ordine invertito scelto da Mauro (2026-12-19)

Pianificata, non implementata. È una **sequenza, non un calendario: nessuna
data di consegna è promessa**. L'ordine è voluto: prima la collezione fisica
diventa affidabile e ritrovabile (v1.1), poi il testing si appoggia a carte
possedute, varianti e meta (v1.2), infine il giorno lega consuma entrambi
(v1.3). Un elemento piccolo e indipendente precede v1.1 perché non dipende
da nulla di tutto questo. Dettaglio scope/valore/dipendenze in
[Frontend Roadmap](../tasks/frontend-roadmap.md#14-roadmap-vnext--inverted-order-chosen-by-mauro).

- **Coda immediata — PDF ufficiale decklist.** PDF pronto da stampare/
  condividere dalla variante scelta, nel layout ufficiale corrente:
  sezioni Pokémon/Allenatore/Energia con quantità, nomi, abbreviazioni set
  e numeri, totali di sezione e totale 60, campi giocatore/evento richiesti
  dal modulo. Anteprima, generazione offline, avvisi espliciti per carte
  non risolte/illegali o totale diverso da 60 (mai correzioni silenziose).
  Valore: check-in senza trascrivere 60 carte a mano. Dipendenze: export,
  validazione e snapshot variante esistenti; il modulo ufficiale corrente
  (campi, lingua, layout) va verificato alla fonte prima di chiamarlo
  "ufficiale", con versione registrata. Fuori scope: invio della lista e
  integrazioni account RK9/Limitless.
- **v1.1 — Collezione profonda.** *Binder/posizione*: luoghi fisici
  (binder, scatola, deck box) con posizione interna opzionale (pagina/
  tasca, divisore, scomparto); copie divise tra luoghi, spostamenti, "dove
  si trova" da dettaglio carta e gap analysis, lista di prelievo per
  costruire un mazzo e lista di rientro. *Ledger*: registro append-only di
  acquisti, vendite, scambi, regali, aperture e correzioni (data, stampa,
  quantità, prezzo/valuta e fonte facoltativi), con riconciliazione delle
  quantità e correzioni come nuove voci, mai sovrascritture silenziose;
  registro personale, non consulenza d'investimento. *Price history*:
  snapshot datati per stampa dalle fonti già usate (prezzi salvati
  TCGdex/Cardmarket e TCGplayer; minimo CardTrader Zero se l'utente ha
  attivato il BYOK), etichettati con fonte, valuta e lingua/condizione se
  disponibili; totali sempre con copertura dichiarata, vuoti mostrati come
  vuoti, refresh su richiesta dell'utente entro termini e limiti delle
  fonti, niente scraping né prezzi inventati. *Sweep scan*: sessione di
  scansione continua per una pila di carte — coda, conferma/correzione di
  ogni riconoscimento, duplicati segnalati, assegnazione a binder/posizione
  ed eventuale voce di ledger, annulla batch, ripresa sessione; fallback
  manuale sempre disponibile. Valore: trovare, prelevare e riporre le copie
  giuste in minuti, e sapere come ogni carta è arrivata e quanto è valsa
  nel tempo. Dipendenze: modello ownership per luogo con migrazione che
  preserva le quantità esistenti, versionamento backup/iCloud, scanner
  VisionKit (tuning OCR su carte reali ancora aperto).
- **v1.2 — Testing lab.** *Gauntlet*: insieme curato di archetipi/liste
  avversarie (da meta pubblicato o manuali), obiettivo di partite per
  matchup, copertura e risultati per la variante esatta in test, priorità
  per quota meta e incertezza; ogni risultato finisce nel match tracker.
  *Diff vs meta*: confronto della variante con snapshot meta e liste
  pubblicate dell'archetipo — tassi di inclusione, carte del field assenti
  e viceversa, tech — con dimensione campione, formato e finestra sempre
  dichiarati; solo descrittivo, nessun verdetto "lista corretta". *AI game
  review* (ex 7.4): review per partita dal Battle Log PTCG Live con AI
  BYOK esistente, separando ciò che il log dichiara da ciò che il modello
  inferisce, payload in anteprima e consenso per richiesta, salvataggio
  opt-in. Valore: prima di un torneo sapere quali matchup rilevanti sono
  davvero testati, dove la lista devia dal field e cosa imparare da una
  sconfitta specifica. Dipendenze: statistiche per variante, snapshot meta
  e import liste; parser Battle Log ancora su fixture sintetiche (servono
  log reali anonimizzati prima di fidarsi della review). Fuori scope:
  motore di simulazione/gioco automatico e verdetti statistici su campioni
  piccoli.
- **v1.3 — Giorno lega.** *Modalità torneo*: dal calendario personale si
  blocca la variante giocata e per ogni turno si registrano in pochi tap
  tavolo/note pairing, avversario e archetipo, risultato e note, con
  record in corso allineato a match tracker e classifiche personali;
  riepilogo di fine giornata; tutto offline (timer di turno/Live Activity
  è una slice possibile, non un impegno). *CP*: registro stagionale dei
  Championship Points per evento (data, tipo, piazzamento, punti) inserito
  manualmente, con totale e storico; eventuale tabella punti bundlata solo
  se versionata e con fonte, proiezioni etichettate come stime; nessun
  accesso ad account ufficiali né pretesa di coincidere col record
  ufficiale. *Carte prestate*: prestiti in uscita e in entrata (stampa,
  quantità, da/a chi, per quale mazzo/evento, rientro atteso), checklist di
  rientro e promemoria locali opt-in; le copie prestate restano possedute
  ma non disponibili per gap analysis finché non rientrano, quelle prese
  in prestito completano un mazzo senza entrare nell'ownership. Valore:
  niente della giornata va ricostruito a memoria e nessuna carta sparisce
  nel deck box di qualcun altro. Dipendenze: calendario personale, match
  tracker, classifiche personali, PDF in coda immediata per il check-in e
  v1.1 binder/ledger per i prestiti. Fuori scope: estrazione automatizzata
  da RK9 o altri sistemi di pairing.

---

### Backlog senza versione assegnata

- **Onboarding primo valore** · Disponibile — una schermata al primo avvio senza mazzi né collezione: importa un mazzo o apri la collezione. Utenti esistenti non la vedono mai; completamento/skip persistito.
- **Import decklist da URL** · Disponibile con limiti dichiarati — fetch HTTPS con cap di dimensione e content-type testuale, estrazione da testo/`pre`/`code`, stesso parser e anteprima dell'import manuale, errori onesti per HTTP/rete/pagina senza lista leggibile. Pagine JavaScript e RK9 (termini che vietano l'estrazione automatizzata): incolla il testo.
- **Ricerca espansioni nel catalogo** · Disponibile — la Search mostra anche le espansioni (nome/abbreviazione/codice) con navigazione all'espansione, accanto ai risultati carta.
- **Rilevanza competitiva in collezione** · Disponibile — badge "Nei mazzi · xN" (copie massime in un mazzo, per `deckLimitID`, qualsiasi stampa) e filtro "Solo carte nei mazzi" nelle opzioni dell'espansione.
- **Notifiche rotazione** · Disponibile opt-in — notifiche locali attivate solo dall'utente in Impostazioni, autorizzazione richiesta al toggle; promemoria settimanale finché carte con la marca in rotazione restano nei mazzi. Nessuna data di rotazione è nota all'app e nessuna viene dichiarata.
- **Scanner per la collezione** · Disponibile in PR #14, da verificare su dispositivo reale — VisionKit (`DataScannerViewController`) legge abbreviazione set e numero stampati, parser/matcher puri nel Domain, aggiunta a collezione o mazzo solo dopo conferma esplicita; dispositivi non supportati, simulatore e permesso negato ricadono su ricerca manuale nome/codice. Tuning OCR su carte reali e permesso fotocamera da provare su device.
- **Pokédex bidirezionale** · Disponibile in PR #14 con limiti dichiarati, da verificare su Mac — tab Pokédex con le specie presenti nel catalogo locale (numero `dexId` TCGDex salvato nei dettagli carta, ricerca per nome/numero, stampe raggruppate con varianti e possesso) e link "Vedi nel Pokédex" dal dettaglio carta. Nome specie derivato dai nomi carta del catalogo, nessuna artwork ufficiale oltre le immagini carta. Carte senza `dexId` dichiarato (sync precedenti a questa feature, sole fonti senza il campo) sono escluse e conteggiate in UI: una nuova sincronizzazione le popola, nessuna migrazione DB (dettagli carta in JSON retrocompatibile).
- **Release readiness** · Disponibile in PR #14, da verificare su Mac/device/portale — privacy policy IT/EN e disclaimer IP in repo e in Impostazioni (Legale, 6 lingue), bozza metadati App Store IT/EN con privacy label ed export compliance (`ITSAppUsesNonExemptEncryption=false`, solo crittografia di sistema), piano screenshot, checklist TestFlight, versione 1.0.0 build 1 in `project.yml`, `PrivacyInfo.xcprivacy` rivisto per Gemini/CloudKit/Limitless/TCGDex (aggiunta ragione UserDefaults `1C8F.1` per l'App Group del widget). App personale di Mauro, mai su App Store: URL privacy, email supporto e metadati store non sono necessari (materiale opzionale in `Docs/release/`). Dettagli in `Docs/release/`.
- **Accessibilità** · Disponibile in PR #14, da verificare su Mac/device — audit statico (`Docs/architecture/accessibility.md`): label VoiceOver localizzate e righe combinate (Pokédex, lista della spesa, chevron decorativi nascosti), Dynamic Type accessibility (tab bar due righe, picker formato a menu, badge filtri elastico), contrasto AA ricalcolato su tutte le coppie reali con tre token chiari scuriti (Studio accent/textSecondary, Album textSecondary) e test estesi, Reduce Motion su carta fullscreen e toast "copiato", haptics coerenti `.selection`/`.success` via `sensoryFeedback`. Restano: giro VoiceOver e XXL su device, Accessibility Inspector, annuncio VoiceOver del toast.
- **Performance** · Disponibile in PR #14, da misurare su Mac/device — signpost `PerformanceSignpost` per ricerca/Pokédex/sync/immagini, indici GRDB additivi schema v3, cache e filtri rivisti; nessun profilo Instruments eseguito nell'ambiente di sviluppo, quindi nessun miglioramento è dichiarato come misurato. Dettagli in `Docs/architecture/performance.md`.
- **Robustezza dati** · Disponibile in PR #14, da verificare su Mac — archivi JSON utente resilienti (`.bak` a ogni salvataggio, quarantena `.corrupt-*` mai cancellata, errore esplicito se primario e backup sono illeggibili, versioni future intoccate), backup del DB prima delle migrazioni, test fuzz su import; percorsi coperti da test il cui esito non è ancora confermato. Dettagli in `Docs/architecture/data-robustness.md`.
- **UX polish** · Disponibile in PR #14, da verificare su Mac — CardDetail con un'unica struttura Studio pulito per i tre temi (cambiano palette e raggio, non il layout), stati vuoti/errore/caricamento condivisi con `PTLStateView` a contenuto tipizzato, onboarding scrollabile a Dynamic Type grande, stringhe italiane residue in Search/Mazzi localizzate.
- **Localizzazione QA** · Disponibile in PR #14 — `tools/verify-l10n.sh` con controlli strict (chiavi mancanti, 6 lingue `translated`, placeholder coerenti, niente `%d` nudo) e advisory (lunghezze, orfane), glossario TCG in `Docs/architecture/localization-glossary.md`; catalogo a 711 chiavi in 6 lingue dopo le feature nuove.
- **Confronto varianti A/B** · Disponibile in PR #14, da verificare su Mac — nella competizione del mazzo: due varianti affiancate con record, n, intervallo di Wilson 95%, split primo/secondo e diff delle liste; confronto descrittivo dichiarato, nessun verdetto statistico forzato (sovrapposizione degli intervalli e avviso campione piccolo espliciti).
- **Piano acquisti con budget** · Disponibile in PR #14, da verificare su Mac — sulla lista carte mancanti: budget EUR persistito, stime solo dai prezzi Cardmarket già salvati in app per la stampa di riferimento (cache locale, nessuna conversione valuta, carte senza prezzo EUR dichiarate e fuori dal totale, disclaimer spedizione/commissioni), righe ordinate per costo stimato con marcatura nel/oltre budget, link di ricerca CardTrader e Cardmarket per carta (solo URL aperti nel browser, nessuno scraping e nessun prezzo marketplace mostrato).
- **Calendario personale leghe/tornei** · Disponibile in PR #14, da verificare su Mac/device — eventi personali CRUD (titolo, tipo, inizio, luogo, note, mazzo) salvati solo sul dispositivo (fuori da backup e iCloud, dichiarato in UI), promemoria locali opt-in per evento (1 ora/1 giorno/1 settimana, permesso chiesto solo all'attivazione, negato = evento salvato senza promemoria), entry in Home con prossimo evento e widget alimentato dagli eventi futuri.
- **Export statistiche CSV/PDF** · Disponibile in PR #14, da verificare su Mac — dalla competizione del mazzo via ShareLink: stesse righe aggregate (varianti, mazzo, avversari, eventi, primo/secondo) in CSV con header stabili e in PDF, ogni riga con n e intervallo di Wilson 95%.
- **Ban list** · Import manuale validato disponibile in PR #14, automatica saltata dichiarata — nessuna API stabile verificata (pokemon.com solo HTML, Limitless senza endpoint ban, flag TCGDex a livello di set): niente scraping fragile e nessun ban inventato, l'app non spedisce nessuna lista. In Impostazioni si importa un JSON schema v1 validato strict (errori tipizzati, niente import parziali), applicato subito a legalità/badge/filtri; contenuto responsabilità di chi importa. Dettagli in `Docs/architecture/ban-list.md`.

Le idee di interfaccia e fondazione sono raccolte nella [Frontend Roadmap](../tasks/frontend-roadmap.md). I dettagli dei flussi sono in [Collezione](../04%20Features/Collection.md), [Mazzi](../04%20Features/Decks.md) e [Ricerca](../04%20Features/Search.md).
