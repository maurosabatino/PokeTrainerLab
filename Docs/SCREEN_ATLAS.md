# Atlante delle schermate di Poké TrainerLab

Inventario delle schermate e dei flussi raggiungibili nell’app iOS. I link **Chiaro** e **Scuro** aprono catture della build reale; le altre righe restano nell’inventario con il motivo per cui manca una foto. Una riga può rappresentare una schermata, un pannello con un compito autonomo o una variante significativa dello stesso flusso. Non contiamo ogni riquadro, menu, messaggio di errore o componente SwiftUI come schermata.

**Mappa:** [Avvio e Home](#avvio-e-home) · [Catalogo e ricerca](#catalogo-e-ricerca) · [Collezione e prezzi](#collezione-e-prezzi) · [Dettaglio carta](#dettaglio-carta) · [Scanner e importazione](#scanner-e-importazione) · [Mazzi](#mazzi) · [Competizione](#competizione) · [Profilo e impostazioni](#profilo-e-impostazioni) · [Stati e superfici di sistema](#stati-e-superfici-di-sistema) · [Banco mazzo](#banco-mazzo)

## In breve

| Home | Espansioni | Mazzi | Pokédex |
|:--:|:--:|:--:|:--:|
| <a href="screenshots/home/home-light.jpg"><img src="screenshots/home/home-light.jpg" width="172" alt="Home in Studio pulito: accesso alla collezione e scorciatoie"></a> | <a href="screenshots/catalog/expansions-light.jpg"><img src="screenshots/catalog/expansions-light.jpg" width="172" alt="Catalogo Espansioni in Studio pulito, con set in evidenza"></a> | <a href="screenshots/decks/decks-dark.jpg"><img src="screenshots/decks/decks-dark.jpg" width="172" alt="Lista Mazzi nel tema Arena"></a> | <a href="screenshots/catalog/pokedex-light.jpg"><img src="screenshots/catalog/pokedex-light.jpg" width="172" alt="Pokédex in Studio pulito con indice delle specie"></a> |

**Legenda:** **Chiaro** = Studio pulito in modalità chiara; **Scuro** = Arena in modalità scura; **Da catturare** = percorso verificato a codice, nessuna foto pubblicata; **Fixture** = servono dati dimostrativi mirati; **Dispositivo** = serve hardware o stato iOS specifico; **Servizio** = richiede integrazione o sorgente esterna. Non tutti i temi e gli stati di una rotta sono rappresentati.

### Avvio e Home

| Schermata / rotta | Come si raggiunge e a cosa serve | Screenshot |
|---|---|---|
| Sincronizzazione iniziale | Avvio senza base locale pronta: preparazione del catalogo, progresso, errore e riprova quando disponibili. Non è il normale aggiornamento in background. | **Fixture**: container locale pulito; catturare anche il retry senza rete. |
| Benvenuto | Primo avvio di un profilo senza mazzi o carte possedute. Presenta le funzioni e porta a Mazzi, Espansioni oppure Home. | [Scuro](screenshots/home/onboarding-dark.jpg) (profilo demo vuoto) |
| Home | Scheda iniziale: saluto, La mia collezione in evidenza, scorciatoie, mazzo attivo, avvisi, calendario, completamento, partite recenti e riepilogo competitivo. | [Chiaro](screenshots/home/home-light.jpg) · [Scuro](screenshots/home/home-dark.jpg) |
| Diagnostica Home | Home → menu «…»: lingua, riepilogo e diagnostica del catalogo locale. | [Scuro](screenshots/home/diagnostics-dark.jpg) |
| Calendario personale | Home → Prossimi eventi → freccia o evento; anche da un risultato della ricerca. Mostra eventi futuri/passati e accesso alla creazione. | [Scuro](screenshots/home/calendar-dark.jpg) (stato vuoto) · [Esempi](screenshots/home/calendar-populated-dark.jpg) (eventi demo passati e in arrivo) |
| Nuovo evento / Modifica evento | Calendario → «+» o evento: data e orario, note, mazzo collegato, promemoria e azioni dell’evento. | [Scuro](screenshots/home/calendar-editor-dark.jpg) (schermata nuovo evento) |

### Catalogo e ricerca

| Schermata / rotta | Come si raggiunge e a cosa serve | Screenshot |
|---|---|---|
| Espansioni | Tab Espansioni: cataloghi internazionale e, se presente, giapponese; set in evidenza, raggruppamento per serie, ricerca, ordinamento e layout lista/griglia. | [Chiaro](screenshots/catalog/expansions-light.jpg) · [Scuro](screenshots/catalog/expansions-dark.jpg) |
| Dettaglio espansione | Apri un set da Espansioni, Ricerca o dalla Vetrina: avanzamento, ricerca, filtri, download offline e azioni multiple sulle carte. Tocca una carta per Lente. | [Versione precedente, scuro](screenshots/catalog/expansion-detail-dark.jpg) |
| Personalizza vista | Dettaglio espansione → primo pulsante della vista (Griglia, Lista o Binder): impostazioni per espansione, lingua e layout, con anteprima prima di salvare. Ricerca, artista, Pokédex e La mia collezione usano lo stesso componente e lo stesso editor, con preferenze locali per superficie. Il toggle Carte mancanti in grigio è indipendente per Griglia, Lista e Binder; il valore predefinito resta attivo solo in Binder. | [Versione precedente, chiaro](screenshots/catalog/expansion-presentation-light.jpg) |
| Griglia e Lista | Griglia da 2, 3 o 4 colonne con nome, numero, codice del set, indicatore di possesso e prezzo in cache configurabili. La Lista ha densità e campi propri, con quantità e modifica rapida opzionali. Il prezzo riguarda la stampa mostrata, preferisce CardTrader Zero se abilitato e presente in cache con lingua/condizione valide; altrimenti usa solo Cardmarket se abilitato. Letture in batch, nessuna richiesta durante lo scroll. Il prezzo condivide la riga del numero quando c’è spazio, passa sotto se è mostrato il codice del set. | [Griglia](screenshots/catalog/expansion-grid-four-light.jpg) · [Lista](screenshots/catalog/expansion-list-compact-light.jpg) |
| Binder | Raccoglitore a pagine, con numero di tasche configurabile, prima pagina vuota opzionale e salto al numero della carta. Le carte mancanti hanno un piccolo badge e, per impostazione predefinita, sono in bianco e nero; l’effetto si può disattivare. I filtri non spostano le tasche. | [Chiaro](screenshots/catalog/expansion-binder-light.jpg) |
| Opzioni dell’espansione | Dettaglio espansione → icona filtri: Tutte/Possedute/Mancanti con conteggi e scelta persistente tra le espansioni, altri filtri e ordinamento. Chip Liquid Glass uniformi e a larghezza piena sotto l’intestazione, con disposizione su più righe quando necessario. Le preferenze di griglia, lista e Binder sono in Personalizza vista. | [Versione precedente, scuro](screenshots/catalog/expansion-options-dark.jpg) |
| Statistiche espansione | Dettaglio espansione → «…» → statistiche: completamento, copie, rarità e panoramica delle carte quando i dati necessari sono disponibili. | **Da catturare**. |
| Selezione multipla in espansione | Dal dettaglio seleziona più carte: operazioni di proprietà/posizione o invio in watchlist, dove i relativi archivi sono disponibili. La soglia watchlist ha una richiesta di conferma. | [Scuro](screenshots/catalog/expansion-selection-dark.jpg) (modalità selezione prima di selezionare le carte; modifiche e conferma non fotografate) |
| Ricerca globale | Lente nella barra superiore: ricerca trasversale tra carte (anche per nome dell’illustratore), set, mazzi, specie ed eventi, con risultati raggruppati per stampa fisica e lingua, e browser condiviso Griglia/Lista/Binder configurabile. | [Chiaro](screenshots/catalog/search-light.jpg) · [Scuro](screenshots/catalog/search-dark.jpg) |
| Filtri di ricerca | Ricerca → filtri: limita risultati e criteri del catalogo senza lasciare la ricerca. | [Scuro](screenshots/catalog/search-filters-dark.jpg) |
| Pokédex | Tab Pokédex: indice delle specie, ricerca per nome/numero, generazioni e layout alternativi. | [Chiaro](screenshots/catalog/pokedex-light.jpg) · [Scuro](screenshots/catalog/pokedex-dark.jpg) |
| Scheda specie | Pokédex → specie; raggiungibile anche da ricerca e Lente quando il numero Pokédex è disponibile. Mostra artwork, dati della specie, collegamenti correlati e stampe locali; toccando una stampa si apre Lente. | [Scuro](screenshots/catalog/pokedex-species-dark.jpg) |

### Collezione e prezzi

| Schermata / rotta | Come si raggiunge e a cosa serve | Screenshot |
|---|---|---|
| La mia collezione | Home o Profilo → La mia collezione: Vetrina, ultime aggiunte, Griglia, Lista o Binder delle carte possedute con presentazione condivisa, ricerca, quantità, valore e ordinamento. | [Chiaro](screenshots/collection/my-collection-light.jpg) · [Scuro](screenshots/collection/my-collection-dark.jpg) |
| La mia collezione — seguito | Scorri oltre la Vetrina: «Vicino al completo», riepilogo e carte possedute con raggruppamento. È lo stesso percorso, non un tab separato. | [Chiaro](screenshots/collection/my-collection-progress-light.jpg) · [Scuro](screenshots/collection/my-collection-progress-dark.jpg) |
| Filtri della collezione | La mia collezione → filtri: limita la collezione personale; ricerca e raggruppamento restano nel relativo elenco. | [Scuro](screenshots/collection/my-collection-filters-dark.jpg) |
| Collezione avanzata | Espansioni → «…» → **Collezione profonda**: posizioni, distribuzione delle copie, movimenti, analisi delle aperture, prezzi e scansione in serie. | [Scuro](screenshots/collection/deep-collection-dark.jpg) (prima vista; gestione completa **Fixture**) · [Esempi](screenshots/collection/deep-collection-populated-dark.jpg) (posizioni sintetiche) |
| Dettaglio posizione | Collezione avanzata → posizione: contenuto, capacità/organizzazione, assegnazioni e azioni per le copie. | [Scuro](screenshots/collection/location-detail-dark.jpg) (contenitore fittizio) |
| Editor posizione / Assegna copia | Collezione avanzata → nuova posizione/modifica; oppure Lente → Collezione → assegnazione. Crea/modifica contenitori e indica dove si trova una copia; sono due pannelli distinti dello stesso flusso. | [Nuovo luogo](screenshots/collection/location-editor-dark.jpg) |
| Registra movimento | Collezione avanzata o Collezione di Lente: acquisto, vendita, scambio o altri movimenti, quantità e valore. | [Scuro](screenshots/collection/ledger-editor-dark.jpg) (scelta della carta prima di registrare il movimento) |
| Watchlist prezzi | Mazzi → Watchlist; Home → avviso quando esiste. Elenco prezzi/soglie, collegamenti alla carta e alle fonti. | [Scuro](screenshots/collection/price-watch-dark.jpg) (stato vuoto; quotazioni e soglie **Fixture**) · [Esempi](screenshots/collection/price-watch-populated-dark.jpg) (soglia demo, senza offerte da account esterni) |
| Soglia e conferma della watchlist | Watchlist → elemento: modifica soglia o conferma la corrispondenza della fonte; soglia disponibile anche in Lente → Mercato. | **Fixture / Servizio** per le proposte di corrispondenza. |

### Dettaglio carta

| Schermata / rotta | Come si raggiunge e a cosa serve | Screenshot |
|---|---|---|
| Lente | Apri una carta da catalogo, collezione, ricerca, Pokédex o mazzo. Artwork intero e sfondo derivato dai suoi colori; stampa, rarità (simbolo ufficiale quando verificato) e finitura distinte. Il pulsante info nella toolbar apre Gioco; l’icona collezione accanto al codice mostra un badge con le copie della stampa in tutte le lingue e apre Collezione. Il prezzo minimo verificato, quando disponibile, apre Mercato. | [Versione precedente, chiaro](screenshots/cards/lens-light.jpg) · [Versione precedente, scuro](screenshots/cards/lens-dark.jpg) |
| Lente — ristampe tra set | In Lente, **Stampe** mostra codice set e numero per ogni stampa. Per Allenatori ed Energie raggruppa anche le ristampe equivalenti di altri set. Esempio: Ordini del Capo, MEG e PAL. | [Scuro](screenshots/cards/lens-cross-set-printings-dark.jpg) |
| Artwork a tutto schermo | Lente → artwork/zoom: vista ingrandibile e accesso alle stampe disponibili. | **Da catturare**. |
| Confronto stampe | Lente → Confronta, quando esistono più stampe: immagini affiancate e scelta della stampa da aprire. | [Chiaro](screenshots/cards/lens-compare-light.jpg) · [Scuro](screenshots/cards/lens-compare-dark.jpg) |
| Indice → Collezione | Lente → copie o Scheda: contatori per stampa e lingua; dati della stampa, posizioni, assegnazioni e movimenti associati. Nei dati, tocca l’illustratore per la ricerca in ambito esatto (altre pagine da 200 stampe, filtri e Griglia/Lista/Binder), oppure il Pokémon per la relativa specie Pokédex e le sue stampe. L’Indice si chiude prima del push nativo nello stack principale. Indietro conserva la carta, la finitura selezionata e il contesto di Lente. | [Chiaro](screenshots/cards/lens-collection-light.jpg) · [Scuro](screenshots/cards/lens-collection-dark.jpg) |
| Indice → Gioco | Scheda → Gioco: regole native, abilità, attacchi, energie, danni e statistiche/collegamenti pertinenti alla carta; i dati variano tra Pokémon, Allenatore ed Energia. | [Chiaro](screenshots/cards/lens-game-light.jpg) · [Scuro](screenshots/cards/lens-game-dark.jpg) |
| Indice → Mercato | Scheda → Mercato: prezzi disponibili, confronto fonti, storico, soglie, stato cache e accesso al negozio; CardTrader dipende dalla configurazione. | [Chiaro](screenshots/cards/lens-market-light.jpg) · [Scuro](screenshots/cards/lens-market-dark.jpg) (nessun prezzo disponibile nella fixture). |
| Corrispondenza CardTrader | Mercato → esito di abbinamento: eventuale scelta della variante e conferma; anche nel preventivo mazzo. | **Servizio / Fixture**: nessun account reale nelle catture. |
| Marketplace in-app | Mercato o Watchlist → collegamento: browser in-app oppure app/browser esterno secondo configurazione e disponibilità. | **Servizio**: non includere account, ordini o dati di vendita personali. |

### Scanner e importazione

| Schermata / rotta | Come si raggiunge e a cosa serve | Screenshot |
|---|---|---|
| Scanner carte | Ricerca o Espansioni → Scanner: riconoscimento dalla camera e ricerca manuale; su dispositivo non supportato appare il fallback, con istruzioni diverse se il permesso è negato. | [Scuro](screenshots/capture/scanner-dark.jpg) (solo fallback senza fotocamera; acquisizione reale **Dispositivo**) |
| Conferma risultato scanner | Scanner → scegli il candidato: verifica stampa/lingua e registra le copie, oppure aggiungi alla coda in modalità scansione in serie. | **Dispositivo / Fixture**: candidato univoco o ambiguo. |
| Scansione in serie (Sweep) | Espansioni → «…» → **Scansione a raffica**, o da Collezione avanzata: prepara la coda, rivedi e conferma insieme le acquisizioni. | **Dispositivo / Fixture**: coda sintetica e permessi appropriati. |
| Importa collezione | Home → Importa collezione oppure Impostazioni: selezione file, analisi, corrispondenze/avvisi e conferma dell’importazione. | [Scuro](screenshots/capture/collection-import-dark.jpg) (prima di selezionare un file; anteprima import **Fixture**) |
| Selettore documento / foto | Da importazione collezione/mazzo, OCR su foto oppure ripristino: interfaccia iOS di selezione file/immagini. | **Dispositivo / Fixture**: non mostrare Drive, Foto o documenti personali. |

### Mazzi

| Schermata / rotta | Come si raggiunge e a cosa serve | Screenshot |
|---|---|---|
| Mazzi | Tab Mazzi: mazzo attivo, libreria lista/griglia, creazione, importazione e accessi a strumenti competitivi, acquisti e watchlist. Per trovare un mazzo per nome si usa Ricerca globale. | [Chiaro](screenshots/decks/decks-light.jpg) · [Scuro](screenshots/decks/decks-dark.jpg) |
| Nuovo mazzo | Mazzi → «+»/Nuovo: dialogo per nome creazione e passaggio al dettaglio. | [Scuro](screenshots/decks/new-deck-dark.jpg) (dialogo prima della creazione) |
| Dettaglio mazzo · Banco | Seleziona un mazzo: griglia o lista con artwork e quantità per stampa, filtri per categoria e mancanti, totale e validità. Il totale resta visibile accanto al tasto di aggiunta; esportazione e dettaglio delle carte restano accessibili. | [Chiaro](screenshots/decks/deck-detail-light.jpg) · [Scuro](screenshots/decks/deck-detail-dark.jpg) |
| Aggiungi o sostituisci carta | Mazzo → modifica/aggiungi: ricerca e selezione delle carte da aggiungere o risolvere, quantità e scelte compatibili. | [Chiaro](screenshots/decks/banco-ricerca-light.jpg) · [Scuro](screenshots/decks/banco-ricerca-dark.jpg) (ricerca di aggiunta; sostituzione e risoluzione righe nella vista lista) |
| Probabilità e mano di prova | Nel dettaglio mazzo, scorri fino agli strumenti di preparazione: calcola probabilità per quantità e simula pesca/rimescolamento. | [Mano di prova](screenshots/decks/deck-hand-dark.jpg) (risultato sintetico di pesca) |
| Strumenti del mazzo | Banco → Strumenti: formato, dettagli della validazione, lista mancanti, note, probabilità, simulatore della mano e collegamento all’area competitiva. | [Scuro](screenshots/decks/banco-strumenti-dark.jpg) |
| Note del mazzo | Mazzo → Note: leggi, modifica e salva note del mazzo. | [Scuro](screenshots/decks/deck-notes-dark.jpg) |
| Importa mazzo e anteprima | Mazzi → Importa oppure anteprima di una classifica torneo: testo/file/URL supportati, riconoscimento righe, avvisi, riepilogo e conferma. | **Fixture**: lista demo con righe risolte e non risolte; URL remoto facoltativo. |
| Importa mazzo da foto | Da Importa mazzo: scegli foto o fotocamera, rivedi risultato OCR e righe non riconosciute prima dell’importazione. | [Avvio](screenshots/decks/deck-photo-import-dark.jpg) (camera non disponibile nel simulatore; esito OCR non fotografato) |
| Importa mazzo condiviso | Da Importa → condivisione: URL/testo condiviso o codice secondo il flusso, anteprima e conferma. | [Scuro](screenshots/decks/deck-qr-import-dark.jpg) (inserimento del codice; scansione live non fotografata) |
| Condividi mazzo via QR | Mazzo → Esporta/condividi: QR o link per portare la lista su un altro dispositivo. | **Fixture**: mazzo demo; nessun QR con dati personali. |
| Esportazione lista ufficiale PDF | Mazzo → Esporta → lista ufficiale: identità/parametri del torneo, anteprima ed esportazione attraverso il foglio sistema. | **Fixture**: nome e Player ID fittizi. |
| Lista acquisti | Mazzi → lista acquisti, se c’è almeno un mazzo: mancanti aggregati, filtri e prezzi/collegamenti dove disponibili. | [Scuro](screenshots/decks/shopping-list-dark.jpg) (carte mancanti da mazzi demo) |
| Preventivo CardTrader | Mazzo/lista acquisti → quotazione dove abilitata: disponibilità, costo e possibili corrispondenze da confermare. | **Servizio / Fixture**, senza collegare account reali. |

### Competizione

| Schermata / rotta | Come si raggiunge e a cosa serve | Screenshot |
|---|---|---|
| Area competitiva del mazzo | Mazzo → Competizione: varianti, registro, confronto statistiche, consistenza, esportazione e matrice matchup. | [Scuro](screenshots/competition/deck-competition-dark.jpg) (vista iniziale) · [Esempi](screenshots/competition/deck-competition-populated-dark.jpg) (varianti e statistiche sintetiche) |
| Nuova partita / Modifica partita | Competizione → «+» oppure partita: avversario, esito, formato, variante, evento, note e log; può essere precompilata da Comandi Rapidi. | [Partita demo](screenshots/competition/match-edit-populated-dark.jpg) · [Nuova partita](screenshots/competition/match-editor-dark.jpg) |
| Matchup e varianti | Competizione → matrice/varianti: editor del matchup, selezione e confronto delle versioni; rinomina ed eliminazione hanno dialoghi propri. | [Editor matchup](screenshots/competition/matchup-editor-dark.jpg) |
| Battle log | Editor partita → rivedi log: lettura integrale di un log allegato alla partita. | **Fixture**: log privo di nomi reali. |
| Testing Lab | Dentro Competizione: obiettivi del gauntlet, sessioni e review, progressi e strumenti per confrontare ciò che si sta testando. | [Scuro](screenshots/competition/testing-lab-dark.jpg) (vista iniziale) · [Esempi](screenshots/competition/testing-lab-populated-dark.jpg) (obiettivi gauntlet sintetici) |
| Aggiungi obiettivo al gauntlet | Testing Lab → aggiungi: seleziona o descrive l’archetipo da testare e i relativi obiettivi. | [Scuro](screenshots/competition/gauntlet-editor-dark.jpg) |
| Game Review e anteprima | Testing Lab → revisione: analizza log e partite; anteprima della richiesta quando la funzione di analisi è disponibile. | **Fixture / Servizio** per l’analisi online. |
| Coaching AI e anteprima | Competizione → Coaching, quando configurato: prepara e mostra la richiesta prima dell’invio; analisi, risultati e stati d’errore. | **Servizio / Fixture**: usare recap fittizi e mai mostrare chiavi. |
| Storico giocatore / Trend | Home → riepilogo competitivo → storico giocatore: rendimenti, storico incontri e andamento. | [Scuro](screenshots/competition/player-history-dark.jpg) (storico di partite demo) |
| Tornei | Mazzi → Tornei, quando la sorgente è disponibile: elenca eventi e apre Metagame, risultati o collegamenti esterni. | [Scuro](screenshots/competition/tournaments-dark.jpg) (lista di eventi pubblici disponibile al momento della cattura; classifiche non fotografate) |
| Risultati torneo / Mazzo classificato | Tornei → evento → classifica; seleziona una posizione per vedere/importare la relativa lista. | **Fixture / Servizio**: torneo+classifica dimostrativi o dati pubblici verificati. |
| Metagame / Confronto col proprio mazzo | Da Tornei o Competizione: filtri formato, archetipi e confronto con un mazzo. | **Fixture / Servizio**: statistiche rappresentative. |
| Tornei personali | Mazzi o Competizione → Tornei personali: archivio ed azione per crearne uno. | [Scuro](screenshots/competition/personal-tournaments-dark.jpg) (archivio vuoto) · [Esempi](screenshots/competition/personal-tournaments-populated-dark.jpg) (tornei sintetici) |
| Dettaglio torneo personale | Tornei personali → evento: classifica, giocatori, registrazione risultati e turni. | [Scuro](screenshots/competition/personal-tournament-detail-dark.jpg) (classifica di giocatori fittizi) |
| Giorno di lega | Mazzi → **Giorno lega**: sessioni, punti campionato, prestiti e accesso al diario della sessione. | [Scuro](screenshots/competition/league-day-dark.jpg) (vista iniziale; sessione popolata nella riga seguente) |
| Sessione di lega e turni | Giorno di lega → avvia o apri sessione: scelta del mazzo, turni con esiti e modifica, chiusura con riepilogo. | [Chiusura](screenshots/competition/league-finish-dark.jpg) (foglio prima del salvataggio) · [Sessione attiva](screenshots/competition/league-session-dark.jpg) (turni demo; sessione conclusa non fotografata) |
| Editor campionato e prestiti | Giorno di lega → aggiungi/modifica voce: registra punti campionato o un prestito di carte. | [Punti campionato](screenshots/competition/league-cp-dark.jpg) · [Prestito](screenshots/competition/league-loan-dark.jpg) |

### Profilo e impostazioni

| Schermata / rotta | Come si raggiunge e a cosa serve | Screenshot |
|---|---|---|
| Profilo | Icona profilo nella barra globale: identità, attività, statistiche e valore collezione, temi veloci, La mia collezione e Impostazioni. | [Chiaro](screenshots/settings/profile-light.jpg) · [Scuro](screenshots/settings/profile-dark.jpg) |
| Impostazioni | Profilo → Impostazioni: identità e formato, lingue, tema, importazioni, backup, cloud, prezzi, notifiche, assistenza e manutenzione catalogo. | [Chiaro](screenshots/settings/settings-light.jpg) · [Scuro](screenshots/settings/settings-dark.jpg) |
| Aspetto e anteprime | Impostazioni → Aspetto: selettore e anteprime dei temi; nel Profilo c’è anche l’accesso veloce. Non è una scheda globale separata. | [Scuro](screenshots/settings/themes-dark.jpg) |
| Profilo Play! e lingua | Impostazioni → Profilo / Play!: identità da torneo, lingua delle carte e formato; il cambio lingua può far partire una sincronizzazione. | [Scuro](screenshots/settings/play-profile-dark.jpg) (campi identità vuoti, lingua e formato visibili) |
| Sorgenti prezzi, CardTrader e Coaching AI | Sezioni Impostazioni: attivazione sorgenti, lingue/condizioni, configurazione e test delle integrazioni. | [Scuro](screenshots/settings/marketplace-dark.jpg) (sorgenti prezzi e stato del portachiavi del simulatore, senza credenziali) · [CardTrader](screenshots/settings/cardtrader-dark.jpg) (disconnesso; nessun account) · [Coaching](screenshots/settings/coaching-dark.jpg) (disattivato; nessun invio o chiave) |
| Backup e ripristino / Cloud | Impostazioni → Backup o Cloud: export/import dati e gestione sincronizzazione iCloud. | [Scuro](screenshots/settings/backup-cloud-dark.jpg) (configurazione locale; nessun ripristino, login o cloud) |
| Catalogo, offline e banlist | Sezioni Impostazioni: spazio/cache, download offline, import banlist, salute e riparazione del catalogo, aggiornamento database e reset con conferma. | [Diagnostica catalogo](screenshots/settings/catalog-health-dark.jpg) (nessuna operazione di reset) |
| Notifiche rotazione | Impostazioni → Notifiche: configurazione degli avvisi di rotazione relativi al catalogo e ai mazzi. | [Scuro](screenshots/settings/rotation-dark.jpg) (configurazione; prompt iOS non fotografato) |
| Aiuto e documenti legali | Impostazioni → Aiuto o Legale → voce: guide in-app, privacy e documenti pertinenti. | [Guida](screenshots/settings/help-start-dark.jpg) · [Privacy](screenshots/settings/legal-privacy-dark.jpg) |

### Stati e superfici di sistema

| Stato / superficie | Nota | Screenshot |
|---|---|---|
| Caricamento, vuoto, no risultati ed errore | Stati da verificare per Home, Espansioni, ricerca, collezione, Pokédex, Mazzi e servizi. Non sono rotte nuove; non simulare un successo quando non ci sono dati. | **Fixture**. Mercato senza quotazioni già illustrato sopra. |
| Widget | Superficie iOS esterna al TabView, basata su snapshot di mazzi, partite ed eventi. | **Dispositivo / Fixture**: mostrare solo snapshot sintetici. |
| Attività live | Superficie di sistema per il torneo/sessione quando supportata; non è una schermata interna. | **Dispositivo / Fixture**. |
| Comandi Rapidi / Siri | L’azione passa alla scheda Mazzi, apre la vista competitiva e può precompilare l’editor partita; nessuna schermata Siri proprietaria. | **Dispositivo / Fixture**. |
| Condivisione, link esterni e autorizzazioni iOS | Share sheet per file/mazzi, browser/app esterne, permessi fotocamera/notifiche e selezione file/foto sono gestiti da iOS. | [Condivisione CSV](screenshots/capture/system-share-dark.jpg) (file di un mazzo demo; nessun invio) |

### Banco mazzo

**Banco mazzo** è l’editor del singolo mazzo, non un nuovo tab. La griglia mostra le stampe effettive e, quando disponibile, il numero di copie possedute per quella stampa. I pulsanti quantità e il filtro dei mancanti usano gli stessi dati del conteggio: i limiti competitivi rimangono condivisi tra ristampe equivalenti. Il layout lista resta disponibile e conserva i controlli di modifica e le alternative; Strumenti raccoglie formato, validazione, probabilità, simulatore, note e area competitiva. Condivisione ed export rimangono nella barra del mazzo.

## Provenienza e aggiornamento

- Catture in italiano, iPhone 17/iOS 27.2 su simulatore. La base contiene due mazzi e 156 possessi sintetici. Nessuna credenziale, profilo reale o dato personale; i prezzi simulati sono indicati come esempi e non sono quotazioni correnti.
- Navigazione principale: build `b1e167e`. Ricerca, Lente e Indice: `df99e88`; in Arena, Mazzi, dettaglio Lente, confronto, Gioco e Mercato sono stati ricatturati a `32d33cd` dopo la correzione di contrasto. I due temi accompagnano la stessa mappa dei percorsi ma non costituiscono copertura di tutti i temi e stati.
- Le catture delle schermate secondarie in Arena provengono dalla build `32d33cd` avviata sullo stesso simulatore; calendario e altri archivi locali possono essere vuoti nella fixture. Lo scanner illustrato è il fallback del simulatore, non una prova della fotocamera.
- Banco: catture dalla build `ad2ab2e` con il mazzo sintetico Dragapult ex · Demo; quantità effettive della fixture, nessuna collezione personale.
- Le catture supplementari dei flussi popolati provengono dal simulatore isolato con base Banco `b7c964c` e fixture di partite, tornei personali, calendario, posizioni, prezzo e watchlist. Banco in Studio pulito e Arena, oltre al dettaglio di Ordini del Capo con ristampe tra set sono stati ricatturati a `c1b0658`.
- Le schede operative supplementari, Benvenuto e il foglio di condivisione CSV provengono dalla build `c1b0658` su due simulatori isolati. Nel foglio di sistema alcune etichette sono in inglese. Cloud, CardTrader e Coaching non sono stati collegati a servizi o account; il CSV di prova non è stato inviato.
- Nuove viste di Espansioni in Studio pulito con il set 30° Anniversario: griglia, lista e anteprima da `d972a64`; Binder da `cf086ec`, con carte mancanti in bianco e nero e possessi di prova.
- Per aggiungere una cattura: avvia un simulatore pulito, usa fixture sintetiche, raggiungi la rotta dall’interfaccia, verifica il contenuto, esporta in JPEG ottimizzato e indica commit, dispositivo, tema e stato verificato. Formato file: `Docs/screenshots/<workflow>/<route>-<light|dark>.jpg`. Non archiviare video di test, dump di accessibilità, DB o schermate con dati personali.
- Fonti della mappa: [RootView](../App/RootView.swift) e [avvio dell’app](../App/PokeTrainerLabApp.swift) per le entrate; [Features](../Features/) per le destinazioni, le condizioni di accesso e le azioni locali. Il [piano screenshot App Store](release/screenshot-plan.md) è separato: questo è un atlante di prodotto, non il materiale promozionale.

### Dettaglio carta: Mercato compatto

- La finitura viene collegata alla stampa effettiva del catalogo, mai al nome grezzo del bucket prezzo. Il prezzo Cardmarket base può riferirsi a una rara olografica; il bucket holo del listino descrive l’attributo reverse. Le eventuali foil parallele o denominate richiedono corrispondenza univoca, senza prezzi presunti. Voci non positive o senza metriche non sono visualizzate. Fonte: [Cardmarket, guida alle carte Pokémon](https://help.cardmarket.com/it/finding-and-listing-pokemon-cards) e [TCGdex, Card](https://tcgdex.dev/reference/card).
- Minimi realmente presenti in alto; statistiche per provider e valuta accanto alla propria etichetta. CardTrader Zero mantiene lingua, condizione, data, conferma mapping, conteggio offerte e refresh; link esatti e filtri restano invariati. TCGplayer è espandibile. Storico in Mercato, con sorgente omogenea (stampa, valuta, lingua, condizione), periodo e punti reali. Con una rilevazione non viene tracciato un grafico. Collezione conserva ubicazioni, movimenti e costo/valore.
- `make marketplace-logos` scarica opzionalmente gli originali dalla [pagina ufficiale Cardmarket Downloads](https://help.cardmarket.com/en/Downloads) e dal [logo CardTrader sul proprio sito](https://www.cardtrader.com/assets/logo/logo_dark-e62b8636f439108b19a69e4307cb7210c9a4ab33c6f1328c4a1990fe7fc9b4e8.svg). Gli asset generati sono ignorati da Git, non vengono scaricati durante l’uso e non sono necessari per la build. Se assenti, il nome originale rimane leggibile e accessibile. Prima di pubblicazione/distribuzione, verificare i diritti di utilizzo dei marchi e degli asset con i rispettivi titolari; non sono di proprietà del progetto.
