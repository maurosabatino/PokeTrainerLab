# Manuale di performance di Poké TrainerLab

Questo manuale guida la progettazione, la review e la verifica delle feature che usano il catalogo, la collezione o attività concorrenti. L’audit del 2026-12-19 descrive i percorsi osservati nel codice di `feature/deck-variants`. I costi riportati sono operazioni verificate nel sorgente, mentre l’impatto su latenze, frame e memoria resta da misurare su iPhone. Non c’è ancora una baseline su dispositivo per questo audit.

## 1. Proteggere il primo contenuto utile

- Separare l’apertura dal completamento. Mostrare prima i dati necessari per leggere o usare la schermata. Caricare poi prezzi, immagini, contatori, statistiche e dati remoti che possono arrivare dopo.
- Progettare ogni percorso considerando catalogo completo, più lingue, collezione ampia e sync attivo. Esplicitare in PR quali cardinalità fanno crescere il lavoro e quante copie del dataset restano in memoria.
- Una schermata che mostra un sottoinsieme deve richiedere quel sottoinsieme. Per griglie, artwork e identità riusare `CardSummary`, filtrando nel repository per set, lingua o identificativi. Riservare `PokemonCard` completo ai percorsi che usano regole, attacchi, abilità o altri campi esclusi dalla proiezione.
- Separare dal percorso di apertura operazioni diagnostiche, esportazioni, riletture integrali, ricostruzioni di indici e manutenzione cache. Avviarle su richiesta o in una fase successiva con un proprio ciclo di vita.
- Conservare l’ultimo snapshot valido durante un aggiornamento quando il contesto è lo stesso. Se cambia lingua, profilo o generazione del catalogo, invalidare esplicitamente lo snapshot e le cache corrispondenti.

## 2. Concorrenza e cancellazione

**MainActor.** I ViewModel pubblicano stato, raccolgono gli input e applicano risultati. Spostare scansioni, ordinamenti estesi, costruzione di indici, JSON, Vision, decodifica immagini e I/O sincrono nei repository o nei worker. Una funzione `async` può eseguire lavoro sincrono prima o dopo una sospensione. Un `Task { ... }` creato in un contesto MainActor può ereditarne l’isolamento. Verificare dove gira il tratto costoso, anche in seguito a un cambio di modalità Swift o di impostazioni di isolamento.

**Confini.** Passare dati immutabili e `Sendable` al worker. Restituire uno snapshot compatto e coerente. Preferire concorrenza strutturata con `async let` per poche operazioni indipendenti e un task group a finestra scorrevole per una collezione di input. Se si usa `Task.detached` per un tratto CPU-bound, assegnargli un proprietario, propagare la cancellazione con `withTaskCancellationHandler` e farla osservare ai loop. La cancellazione del chiamante e un controllo di generazione al ritorno risolvono due problemi distinti: fermare il lavoro e impedire pubblicazioni obsolete.

**Ciclo di vita.** Usare `.task` e `.task(id:)` per lavoro legato alla vista. Usare un identificatore stabile che includa gli input rilevanti. Dopo ogni `await` che precede la pubblicazione, verificare cancellazione e generazione. Controllare periodicamente la cancellazione anche in scansioni, elaborazioni OCR e al passaggio tra batch. Nel caso di scritture, fermarsi ai confini sicuri definiti dall’operazione e preservare la semantica dei retry. Un attore può ammettere altri messaggi mentre è sospeso, quindi ricontrollare le precondizioni dopo un `await` prima di mutare stato condiviso.

**Concorrenza limitata.** Non accodare un child task per ogni riga se basta una finestra di richieste attive. Separare i limiti di DB, rete e decode. Condividere il limite quando prefetch, sync e richieste visibili competono per la stessa risorsa. Dare priorità alla richiesta visibile e riempire un posto al completamento di un task precedente. La Collezione pre-carica attualmente i metadati con una finestra di quattro. Questo valore è un esempio locale, da misurare altrove secondo la risorsa.

**Lavoro condiviso.** Condividere richieste già in corso con una chiave che identifichi input e versione dei dati. Separare la cancellazione di un consumatore da quella del lavoro comune. L’image pipeline conta i consumatori e cancella il download sottostante quando esce l’ultimo. Per la ricerca interattiva usare debounce o coalescing, annullare il calcolo sostituito e applicare solo il risultato dell’input corrente.

Riferimenti nel repository: [SearchViewModel](../../Features/Search/SearchViewModel.swift), [preload metadati](../../Features/Collection/Expansion/PreloadExpansionMetadataUseCase.swift), [image pipeline](../agents/image-cache.md).

## 3. Dataset, GRDB e persistenza

| Caso | Approccio da usare in review |
|---|---|
| Contatori e dashboard | Aggregare vicino ai dati con query mirate. Controllare che una query per schermata non ripeta un’aggregazione equivalente già in corso. |
| Lookup di righe note | Deduplicare gli ID una volta, usare un batch e raggruppare il risultato. Le proiezioni per ID in GRDB usano chunk da 500 parametri. |
| Lista o ricerca ampia | Definire un limite del risultato materializzato, anche quando si mostra il conteggio totale. Valutare paginazione con ordinamento stabile e chiave di parità. Un `prefix` applicato dopo aver materializzato o ordinato tutto non limita quel lavoro. |
| Indice in memoria | Dichiarare chi lo possiede, quali dati contiene, come si condivide e quando scade. Chiave almeno per lingua e revisione del catalogo quando influenzano il risultato. Evitare di trattenere simultaneamente payload completi e più indici equivalenti. |
| Scrittura di molte righe | Usare le API batch esistenti o una transazione con semantica esplicita. Coalescere checkpoint e aggiornamenti intermedi compatibilmente con ripresa e durabilità. |
| Archivio JSON | Evitare dettagli e I/O di tutto l’archivio a ogni azione. Misurare lettura, decodifica e riscrittura su volumi realistici. Per input esterni applicare limiti prima di materializzare i byte e rispettare gli accessi security-scoped nel worker. |
| Query nuova o modificata | Controllare `EXPLAIN QUERY PLAN` su un fixture voluminoso e distinguere scansione, indice, join e ordinamento temporaneo. Evitare nuovi indici o migrazioni senza evidenza e autorizzazione. |

Preservare la semantica degli identificativi. `variantID` identifica la stampa posseduta, `deckLimitID` governa equivalenza e limiti del mazzo, la lingua fa parte dell’identità di lookup dove previsto. Verificare duplicati, risultati mancanti, ordinamento, fallback di lingua e parità fra proiezione e record completo. Tenere brevi le transazioni e lasciare rete, I/O estraneo alla query e calcolo non necessario alla consistenza fuori dalla transazione.

Riferimenti nel repository: [repository e proiezioni](../../PokeTrainerLabData/Sources/PokeTrainerLabData/Persistence/Repositories.swift), [schema GRDB](../agents/grdb-schema.md), [identità delle carte](../agents/card-identity.md).

## 4. SwiftUI, immagini e progressi

- Tenere `body` e proprietà consultate da `body` economici. Derivare filtri, gruppi e ordinamenti quando cambiano gli input. Evitare che la proprietà letta da ogni cella costruisca un nuovo dizionario o scandisca la collezione.
- Separare nella gerarchia le viste con frequenze di aggiornamento diverse. Un indicatore di sync si può aggiornare senza invalidare tutta una griglia. Pubblicare risultati e progressi a blocchi, con una pubblicazione finale coerente.
- Usare ID stabili e liste o griglie lazy con un solo viewport coerente. Una gerarchia lazy limita le viste create, mentre filtri, sort e immagini richiesti prima della costruzione delle celle continuano a costare.
- Usare `CachedAsyncImage` e scegliere il bucket coerente con la dimensione renderizzata. Mantenere downsampling, cache limitate, deduplica e cancellazione della pipeline. Per cache piene misurare anche scansioni della directory, eviction e decode simultanei.
- Limitare il prefetch a intenti concreti. Il branding e le carte visibili hanno profili diversi. Evitare download di artwork per tutto il catalogo come effetto collaterale dell’apertura di una tab.
- Quando si aggiunge una funzione costosa in una schermata, strumentare separatamente database, compute, pubblicazione e rendering. Usare marker a cardinalità limitata e payload privi di nomi di carte possedute, query digitate, contenuti utente, URL con credenziali o token.

Riferimenti nel repository: [pattern SwiftUI](../agents/swiftui-patterns.md), [pipeline immagini](../agents/image-cache.md). [Guida Apple alle prestazioni SwiftUI](https://developer.apple.com/documentation/xcode/understanding-and-improving-swiftui-performance)

### Budget di frame e fluidità delle griglie (slice J, 2026-12-20)

Obiettivo Dex-like: lo scroll di mosaici e liste non deve mai pagare
lavoro proporzionale alla collezione o effetti ripetuti per cella.
Budget dichiarati (target di progetto, **non misure**: nessuna
cattura Instruments è stata eseguita per questa slice, vedi §6):

| Superficie | Budget |
|---|---|
| Frame durante scroll (ProMotion 120 Hz) | 8,3 ms totali; body SwiftUI + layout delle celle materializzate ≤ ~4 ms, il resto a compositing/presentazione. A 60 Hz il tetto è 16,7 ms |
| Effetti per cella | **Una** shadow tight al massimo (`ptlCardArtworkShadow` oppure `PTLShadow.gridCell`, mai entrambe impilate; `PTLShadow.none` non installa nemmeno il modifier). Niente blur, material, blend mode o gradient animati per cella; blur/material solo su superfici singole (fullscreen, banner) |
| Placeholder artwork | Statico in griglia/lista. Lo shimmer è solo per gli skeleton di primo caricamento, **una** sweep sul container, mai un'animazione in loop per cella |
| Decode thumbnail | Bucket coerente con la superficie renderizzata a 3x: `rowThumbnail` 256px per righe (~46×64pt), sprite e backdrop sfocati; `thumbnail` 512px per la griglia a 3 colonne (~134×187pt ≈ 561px sul lato lungo: abbassarlo ammorbidirebbe l'artwork); `detail`/`fullscreen` solo per superfici singole |
| Invalidazioni | Anchor di scroll/prefetch e frame di hit-testing in reference box fuori da `@Observable`/`@State` osservato: l'apparizione di una cella non invalida la griglia. Totali e derivati O(n) calcolati al cambio degli input, mai in `body`. Una sola `LazyVGrid` per lista/mosaico: il toggle cambia colonne, non distrugge identità, posizione di scroll e fase immagini |
| Prefetch | Solo finestra limitata oltre l'ancora materializzata (`PTLImagePrefetchWindow`, 18 item ≈ 6 righe), debounce 250 ms con cancellazione al movimento dell'ancora, max 2 in parallelo, disk-only a priorità `.prefetch` dietro il lavoro visibile nel gate condiviso, cancellato all'uscita dalla schermata. Mai l'intero set all'apertura |

Verifica richiesta su device (Release, `make release-run`): scroll
rapido e lento di Espansione (set grande, artwork non in cache),
La mia collezione, Pokédex e Ricerca album; Instruments SwiftUI +
Time Profiler per body/invalidazioni, hitch durante il fling,
memoria con cache immagini fredda e calda. Finché quella cattura
non esiste, questa slice dichiara solo costi rimossi nel sorgente
(pass di compositing, animazioni, decode e scansioni evitati), non
frame rate o tempi migliorati.

## 5. Audit del branch

Le priorità qui ordinano il prossimo lavoro. **Alta** indica un costo integrale o sincrono verificato in un percorso frequente. **Media** indica un costo scalabile o una contesa da riprodurre. **Osservare** indica un percorso già limitato in punti importanti, da includere comunque nella traccia. Le priorità non certificano la causa di un blocco.

| Area | Evidenza nel codice | Prossima verifica o intervento |
|---|---|---|
| Avvio e Home · Alta | Il container creato durante l’inizializzazione apre il DB su disco in modo sincrono. Home usa aggregati e lavoro concorrente limitato, ma l’offline può avviarsi poco dopo l’apertura. [Avvio](../../App/PokeTrainerLabApp.swift#L16), [apertura DB](../../App/AppDependencyContainer.swift#L174), [Home](../../Features/Home/HomeViewModel.swift#L95) | Misurare primo avvio, avvio a caldo e prima apertura dopo migrazione. Separare apertura, backup/migrazione, primo contenuto e punto di avvio della sync. |
| Collezione · Osservare | La griglia usa una sola `LazyVGrid` e pubblica il primo elenco prima dell’arricchimento. Il possesso usa una proiezione per ID. I cache miss dei metadati eseguono ancora una query per set con una finestra limitata. [Vista](../../Features/Collection/CollectionView.swift#L228), [caricamento](../../Features/Collection/CollectionViewModel.swift#L72), [cache miss](../../Features/Collection/Expansion/PreloadExpansionMetadataUseCase.swift#L66) | Confrontare entrata a freddo e a caldo con sync accesa e spenta. Se i cache miss competono con la griglia, preparare i contatori durante il salvataggio del set o leggere proiezioni in batch. |
| Espansione · Media | Il refresh legge tutti i possessi. Filtro, group-by, ordinamento e riepiloghi ricalcolano sul MainActor a ogni modifica dei criteri. I dati della carta restano circoscritti al set. [Possesso e filtri](../../Features/Collection/Expansion/ExpansionViewModel.swift#L380) | Misurare set grandi, ricerca rapida e incremento di una copia. Circoscrivere il possesso agli ID del set e restringere l’invalidazione quando cambia una sola stampa. |
| Ricerca · Alta | Il primo accesso carica record completi, costruisce indice e specie e conserva catalogo e indice. Le query interattive hanno debounce, risultati limitati e cancellazione propagata. La costruzione iniziale usa task detached separati senza lo stesso collegamento di cancellazione. [Setup](../../Features/Search/SearchViewModel.swift#L100), [query](../../Features/Search/SearchViewModel.swift#L291) | Misurare primo carattere su catalogo completo e riapertura mentre l’indice è in costruzione. Definire uno snapshot condivisibile e mantenere i dettagli necessari ai filtri sulle regole. |
| Pokédex · Alta | Legge il catalogo completo, poi filtra per lingua e costruisce la mappa del possesso sul MainActor prima di delegare la costruzione del Pokédex. [Load](../../Features/Pokedex/PokedexViewModel.swift#L87) | Misurare query e preparazione separatamente. Restringere la lettura alla lingua preferita, preservando il fallback in assenza di righe. Valutare una proiezione specifica con dati specie. |
| Mazzi e Lista acquisti · Alta | La griglia Mazzi carica tutto il catalogo per risolvere immagini di ID già noti. Il dettaglio carica catalogo e possesso e costruisce subito la mappa e l’indice. La Lista acquisti usa proiezioni mirate ma attende anche la risoluzione delle rappresentanti e la cache prezzi. [Griglia](../../Features/Decks/DecksView.swift#L338), [dettaglio](../../Features/Decks/DeckDetail/DeckDetailViewModel.swift#L147), [acquisti](../../Features/Decks/ShoppingList/ShoppingListViewModel.swift#L82) | Sostituire il lookup artwork con un batch mirato. Separare prima apertura del dettaglio da ricerca carte. Misurare l’arrivo dei prezzi rispetto alle righe già utilizzabili. |
| Scanner e inserimento manuale · Media | L’indice scanner condivide un caricamento per istanza. I callback VisionKit possono avviare più elaborazioni. Il controllo di generazione scarta esiti superati, ma non interrompe il matching detached già partito. [Callback](../../Features/CardScanner/DataScannerRepresentable.swift#L104), [matching e indice](../../Features/CardScanner/CardScannerViewModel.swift#L140) | Tracciare più frame in rapida successione. Limitare a un’elaborazione attiva e al più un ultimo input pendente, preservando il tap esplicito. |
| Impostazioni e backup · Alta | La sezione diagnostica avvia una lettura del catalogo completo con la propria `.task`. Calcolo salute e piano di riparazione sono sincroni nel modello. Backup e restore fanno I/O e JSON sincroni sul percorso MainActor. Restore usa scritture batch, mentre l’export legge una nota per mazzo. [Diagnostica](../../Features/Settings/CatalogHealthSection.swift#L37), [backup](../../Features/Settings/BackupExportViewModel.swift#L270) | Spostare diagnostica su azione dedicata. Misurare catalogo e backup ampi, poi isolare serializzazione e lavoro su file e usare snapshot o lookup collettivo delle note. |
| Collezione avanzata e Lega · Media | Collezione avanzata legge sezioni e registri completi e poi riconcilia gli ID con proiezioni mirate. Il selettore prestiti carica proiezioni solo quando richiesto, ma per ogni query rifà il folding durante la scansione. [Collezione avanzata](../../Features/Collection/Deep/DeepCollectionViewModel.swift#L72), [prestiti](../../Features/LeagueDay/LeagueDayViewModel.swift#L139) | Usare un fixture con storico lungo. Misurare separatamente snapshot, registri e filtro. Costruire una sola volta le chiavi normalizzate e valutare pagine per storico e sessioni. |
| Immagini e offline · Media | La pipeline limita, condivide e promuove le richieste visibili già accodate. Il primo write o il superamento del cap può enumerare e ordinare tutti i file nello stesso attore che serve le richieste. [Download](../../Data/ImageCache/ImageDiskCache.swift#L125), [eviction](../../Data/ImageCache/ImageDiskCache.swift#L328), [offline](../../App/OfflineDownloadManager.swift#L110) | Ripetere apertura e scroll con cache vicina al cap e prefetch attivo. Isolare la durata di eviction e verificare se accoda cache hit, pubblicazioni del progresso e richieste visibili. |
| iCloud, CardTrader e competizione · Media | iCloud raccoglie tutta la zona per pass e usa merge e scritture batch. CardTrader calcola i preventivi mazzo in sequenza su richiesta. Il laboratorio usa storage locale e richieste meta separate. [iCloud](../../PokeTrainerLabData/Sources/PokeTrainerLabData/CloudSync/UserDataSyncEngine.swift#L225), [preventivi](../../Features/CardTrader/CardTraderQuoteService.swift#L83), [laboratorio](../../Features/Decks/Competition/TestingLabViewModel.swift#L166) | Misurare archivio grande, ritardi del provider e annullamento. Conservare limiti, semantica di delete e rate limit quando si valuta un cursore o un diverso grado di parallelismo. |

### Interventi successivi all’audit

- Avvio: apertura e migrazione del DB fuori dal MainActor, registrazione anticipata dei task iOS e ripresa offline dopo il primo caricamento locale di Home. Le query diagnostiche di Home partono quando si apre il pannello.
- Catalogo: lookup mirato per artwork e scheda mazzo, ricerca carte del mazzo avviata dal selettore, Pokédex limitato alla lingua quando disponibile. Ricerca globale carica l’indice al primo input attivo, con costruzione cancellabile. Continua a usare le carte complete per i filtri su regole e la ricerca trasversale alle lingue.
- Impostazioni: diagnostica su richiesta e calcoli fuori dal MainActor. Backup legge le note in batch e sposta serializzazione e I/O su file fuori dal percorso interattivo.
- Flussi secondari: possesso circoscritto all’espansione, un frame OCR in elaborazione con al più un ultimo frame in attesa, indice normalizzato per il selettore prestiti e una lettura coerente dello storico della Collezione avanzata. I prezzi locali della Lista acquisti possono arrivare dopo le righe.
- Aggiunti intervalli per apertura DB, query Home, artwork Mazzi, backup, storico, eviction immagini e pull iCloud. Eviction e lettura della zona iCloud mantengono le politiche esistenti in attesa di una misura che giustifichi cambiamenti a cache e sincronizzazione.

## 6. Protocollo di misurazione e review

1. Registrare commit, build, modello iPhone, iOS, scenario, quantità di set/carte/lingue/possessi, stato cache e attività in background. Usare dati sintetici o un fixture locale rappresentativo per gli allegati condivisi. Per i confronti usare lo stesso dispositivo e configurazione Profile.
2. Catturare avvio a freddo, riapertura a caldo, ingresso da un’altra tab, scroll e digitazione rapida. Ripetere il flusso con sync o prefetch simultanei quando rilevante. Per cancellazione uscire, cambiare input e rientrare mentre il lavoro è ancora in corso.
3. Usare **SwiftUI** e **Time Profiler** per costo dei body, frequenza di invalidazione e thread principale. Usare **Hangs** per distinguere una lunga esecuzione CPU da un’attesa con contesa. Usare **Allocations** per il picco di memoria e **Points of Interest** per correlare intervalli e interazioni.
4. Filtrare il sottosistema `com.maurosabatino.poketrainerlab`, categoria `Performance`. Per Collezione misurare da `Collection.Open` a `Collection.GridAppeared` e confrontare con `Collection.InitialSummariesPublished`. Gli intervalli `Collection.SetIndex`, `Collection.OwnedCardProjection`, `Collection.Metadata`, `Collection.MetadataCacheMiss` e `Collection.PublishSummaries` aiutano a localizzare il lavoro. `GridAppeared` è il callback di apparizione SwiftUI, per il frame effettivo usare la timeline dello strumento.
5. Confrontare più ripetizioni, riportando mediana e casi peggiori osservati. Annotare tempo al primo contenuto, intervalli lunghi del MainActor, hitch, memoria di picco, query/decodifiche e richieste duplicate. Convalidare le prestazioni insieme a ordinamento, contatori, fallback, persistenza e risultati dopo cancellazione.

In PR, includere input massimo previsto, risorsa limitata, chiave di cache, invalidazione, regola di cancellazione e scenario da misurare. Aggiungere fixture deterministici per parità e regressioni strutturali come numero di query, chiamate duplicate o pubblicazione di risultati obsoleti. [DomainPerformanceTests](../../PokeTrainerLabDomain/Tests/PokeTrainerLabDomainTests/Cards/DomainPerformanceTests.swift) offre misure sintetiche per indici e filtri. La build e i test di correttezza non sostituiscono una cattura del comportamento su dispositivo.
