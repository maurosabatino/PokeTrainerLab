# Audit performance — liste lunghe e catalogo (2026-12-19)

Audit statico su PR #14 (head `df3125c`). Nessuna misura su device in
questo ambiente: le severità sono da analisi del codice, i numeri citati
sono derivati dal codice o dal DB locale campione (20.563 carte, 171 set),
mai stimati come tempi. La conferma richiede Instruments sul device
(template SwiftUI + Time Profiler + Allocations) e gli scroll test sotto.

## Già a posto (non regredire)

- Identity stabili nelle liste lunghe (variantID, slot id, dexID, set id);
  nessun `id: \.offset` nelle liste grandi.
- Filtri stored con debounce (Search 180 ms detached, Pokédex 120 ms,
  Expansion stored), indice di ricerca pre-foldato.
- DatabasePool con letture concorrenti, indici v3 sulle query reali,
  aggregati SQL in Home, delta pricing per variantIDs.
- Coalescing download immagini, cap disco 512 MiB LRU, cap memoria
  NSCache con costo reale, sprite-first nelle superfici leggere.
- Blur/glass solo su superfici singole, non per cella.

## Corretto in questo giro

1. **Prefetch immagini senza decode** (`ImageDiskCache.prefetch`): prima
   decodificava a 1600px e popolava la NSCache, sfrattando le celle
   visibili. Ora download + validazione header + scrittura disco.
2. **Decode disco fuori dall'actor**: lettura file e decode in task
   detached; una cella visibile non aspetta più dietro un decode di
   background. `urlCache = nil` (niente doppia cache di sistema),
   `clearCache` cancella gli in-flight.
3. **Resolver localizzato batch** (`LocalizedCardResolver.resolve([_])`):
   una query fallback per tutti i record invece di una `fetchOne` per
   carta senza regole (N+1 a ogni caricamento catalogo intero).
4. **Collezione: rebuild coalescati**: metadata/ownership arrivano set
   per set (centinaia); rebuild + sort completo a ogni arrivo era
   O(n²) sul MainActor. Ora pubblicazione al massimo ogni 250 ms con
   flush finale; conteggi senza `flatMap` allocante.
5. **Progresso prefetch Expansion**: pubblicazione solo al cambio di
   percentuale intera, non a ogni immagine (ogni tick ri-valutava il
   body dell'intera griglia).
6. **ShoppingList**: `purchasePlan` calcolato una volta per render e
   passato a header e lista (prima 2 ricalcoli completi per render,
   a ogni tasto nel campo budget).
7. **Ricerca**: query foldata una volta in `FilterCardsUseCase`, non
   per carta (`matches(normalizedQuery:)`).
8. **Pokédex**: `availableGenerations` stored al load, non ricalcolato
   (map+Set+sort su ~1k specie) a ogni render.

## Trovato, non corretto ora (serve device o slice dedicata)

### Alta/media

- **Nessun downsampling per dimensione di display**: decode cappato a
  1600px per tutto (griglia 3 colonne, sprite 72pt, logo) e URL sempre
  `high.webp`. Una carta al cap costa ~7,3 MB in RAM (derivato:
  1600×~1146×4B), quindi la NSCache da 48 MiB tiene ~6 carte e lo
  scroll ri-decodifica da disco in continuazione. Fix strutturale:
  `image(for:maxPixelSize:)` con bucket thumbnail/detail/fullscreen e
  chiave cache URL+bucket; variante `low` TCGDex per le griglie.
  Da misurare prima/dopo con Allocations.
- **Catalogo intero per bisogni minimi**: `cards()` senza filtro lingua
  né limite, con decode di fino a 5 blob JSON per carta, usato da
  Search/DeckDetail/Shopping/Pokédex/Scanner/Decks/Backup. Serve una
  proiezione leggera (senza regole/dettagli) per liste e artwork e
  query mirate (`cards(ids:)`, `ownerships(variantIDs:)`, aggregato
  SQL per il valore collezione in Profilo).
- **Restore backup / apply iCloud O(n²)**: salvataggio elemento per
  elemento, ogni save ricarica e riscrive l'intero archivio JSON
  (+ `.bak`); ownership una transazione per riga. Servono API batch
  (`saveAll`, una transazione) e cache envelope negli actor file.
- **Scanner sul MainActor**: match OCR su tutto il catalogo con
  ri-normalizzazione per carta a ogni riconoscimento. Serve indice
  precalcolato e match fuori dal MainActor.
- **Collezione: doppia lettura set-per-set** (preload metadata +
  ownership summary, `Set` owned ricostruito per set). Aggregato SQL
  per set sul modello di `seriesProgressRows` chiuderebbe il tema.
- **Cancellazione immagini inefficace allo scroll**: download condiviso
  senza refcount dei waiter; scroll veloce scarica ogni cella toccata
  in competizione con le visibili; nessun limite globale né priorità
  (prefetch 4 + offline 6 + branding 2 si sommano). Refcount con
  cancellazione a zero + limiter globale visible > prefetch.
- **Prefetch branding intera catena**: fino a 12 candidati per set
  scaricati mentre la UI si ferma al primo successo; 404 mai cachati
  e ri-richiesti a ogni pass. Fermarsi al primo successo per set +
  negative cache con TTL.
- **Search pre-debounce sul MainActor**: risultati globali/espansioni
  calcolati sincroni a ogni tasto prima del debounce; nessun cap ai
  risultati. Spostare dentro debounce/detached, pre-foldare i nomi.
- **DeckCompetition**: statistiche computed lette 2–4 volte per render
  (rifiltro+sort ogni lettura); snapshot stored a load/selezione.
- **Toggle lista/mosaico**: in 5 schermate rami if/else diversi —
  celle distrutte/ricreate, scroll perso, placeholder flash. Collection
  e Decks fanno già bene (stessa LazyVGrid, cambiano le colonne).
  PriceWatch ha LazyVGrid dentro una riga di List: niente laziness.
- **Sync**: chunk chiusi di 6 nel DetailFetcher (straggler blocca il
  chunk), fasi EN/localizzata seriali, progress per elemento sul
  MainActor. Sliding window + throttle progress.

### Bassa

- Shadow per cella nelle griglie (pass offscreen), holo blend in tema
  album per cella, ProgressView UIKit per cella griglia set: validare
  con scroll test su device prima di toccare il design.
- Flicker CachedAsyncImage: reset phase a ogni riapparizione, nessun
  peek sincrono nella NSCache.
- `touch` LRU a ogni disk-hit, scan directory completi sull'actor in
  stats/prune, `enforceDiskCap` mai chiamato al lancio.
- Archivi JSON senza cache: decode completo a ogni lettura, anche due
  volte in parallelo (DeckCompetition).
- Indice `(language, source_provider)` mancante; subquery correlata in
  `diagnosticSetRows`; `cards(matchingName:)` LIKE senza LIMIT.
- Foto OCR a piena risoluzione prima del riconoscimento.


## Corretto nel giro successivo (stesso giorno)

- **Downsampling per bucket** thumbnail 512 / detail 1024 / fullscreen
  1600, cache memoria chiave URL+bucket, disco condiviso per URL.
- **Pipeline immagini centralizzata**: `PTLImagePipeline` unico servizio
  tipizzato (richiesta con candidati/intento/priorità, fallback, cache,
  downsampling, coalescing con refcount e cancellazione allo scroll,
  prefetch disk-only, usage/clear); `CachedAsyncImage` sottile, call site
  dichiarano solo intento/dimensione. Shadow griglia alleggerite.
- **Proiezione leggera catalogo** `CardSummary`/`cardSummaries()` senza
  blob JSON, adottata nei percorsi liste/gap/shopping.
- **Restore/iCloud batch**: `saveAll` una riscrittura/transazione per
  archivio (mazzi, varianti, note, partite, matchup, ownership).
- **Scanner fuori MainActor** con indice normalizzato precalcolato.
- **Toggle lista/mosaico** a griglia unica (colonne variabili) in
  Search/Pokédex/dettaglio specie/Shopping/Expansion/PriceWatch.

## Corretto nel giro residui (stesso giorno)

- **Branding chain con vincitore ricordato**: identità catena =
  fingerprint candidati ordinati; vincitore persistito (TTL 30 giorni,
  cap 512) provato per primo, dimenticato solo su fallimento definitivo;
  prefetch branding = una unità per catena, stop al primo successo,
  `failed` solo se nessun candidato carica.
- **Search debounce-first**: nessuno scan a ogni tasto; un calcolo
  detached cancellabile dopo il debounce, generation guard, cap
  dichiarati in UI (carte 200, espansioni 24), indici pre-foldati.
- **Sync sliding window + gate globale**: DetailFetcher a finestra
  scorrevole (niente chunk chiusi); `DownloadConcurrencyGate` limite 6
  condiviso sync/immagini con priorità interactive > standard >
  background e promozione dei download visibili.

Restano da misurare su device con Instruments (checklist sotto) e i punti
minori non toccati: DeckCompetition snapshot, flicker/peek sincrono.

## Da verificare su device (Instruments)

1. Scroll Collezione durante preload metadata/ownership: frame drop
   prima/dopo il batching (signpost + SwiftUI template).
2. Scroll griglia espansione con prefetch attivo: decode e memoria
   (Allocations: picco e churn NSCache) — decide il bucket thumbnail.
3. Ricerca con catalogo completo offline: tempo keystroke→risultati.
4. Toggle lista/mosaico su Search/Pokédex: flash placeholder e perdita
   posizione scroll.
5. Restore di un backup grande: tempo e blocco UI.
6. Scanner su catalogo completo: latenza riconoscimento.

I test `DomainPerformanceTests` (measure senza baseline) coprono build
indice, filtro carte e build/filtro Pokédex a scala catalogo: impostare
una baseline in Xcode sul Mac per trasformarli in gate.
