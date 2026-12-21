# PokéAPI — arricchimento Pokédex

La scheda specie del Pokédex (costruita dal catalogo locale TCGDex,
raggruppando le stampe per `dexId`) viene arricchita con dati descrittivi
della specie da [PokéAPI](https://pokeapi.co) v2: gratuita, nessuna chiave,
nessun account.

## Cosa viene mostrato

- Nome localizzato, genere (es. "Pokémon Fiamma"), generazione, tipi.
- Descrizione Pokédex nella lingua dell'app quando PokéAPI la fornisce;
  altrimenti in inglese, **dichiarato** in UI (il portoghese, ad esempio,
  non ha testi Pokédex per la maggior parte delle specie).
- Catena evolutiva completa (anche ramificata, es. Eevee): ogni stadio è
  cliccabile se la specie è presente nel catalogo locale; se non lo è,
  viene detto esplicitamente invece di aprire una scheda vuota.
- Forme/varietà etichettate (Mega X/Y, forme regionali, Gigamax…) con i
  loro tipi; la forma base è etichettata come tale.
- Sotto, invariate: le carte della specie raggruppate per stampa
  (Mega/ex incluse, stessa specie) con possesso.

Nessun artwork ufficiale: le immagini restano quelle delle carte TCGDex
del catalogo locale. Gli sprite PokéAPI non vengono né richiesti né
modellati nei DTO.

## Come funziona

- **On-demand**: aprendo una specie si scaricano solo
  `pokemon-species/{dexId}`, la sua `evolution-chain/{id}` e i
  `pokemon/{id}` delle sue varietà (massimo 12, forma base per prima;
  le varietà oltre il cap sono elencate senza tipi). Mai l'intero dex.
- **Cache aggressiva e persistente**: ogni risposta è salvata su file in
  Application Support (`PokeTrainerLab/PokeAPICache`), considerata fresca
  per 180 giorni (i dati specie cambiano al massimo a ogni generazione
  di giochi). Offline o con PokéAPI irraggiungibile viene servita la
  copia scaduta; senza nessuna copia la sezione dichiara i dati non
  disponibili e le carte TCGDex restano utilizzabili (fallback offline).
- **Fair use PokéAPI**: richieste serializzate in un actor con spacing
  minimo 0,35 s, `User-Agent` descrittivo
  (`PokeTrainerLab/1.0 (personal iOS app; +https://github.com/maurosabatino/PokeTrainerLab)`),
  backoff limitato su HTTP 429 rispettando `Retry-After`, cap dimensione
  risposta 4 MB.
- Catena evolutiva o tipi di una varietà non disponibili non fanno
  fallire la scheda: l'arricchimento parziale viene mostrato com'è.

## Dove sta il codice

- Domain: `Models/Cards/PokedexEnrichment.swift` (modelli + risoluzione
  lingua con fallback dichiarato + stadi evolutivi),
  `Repositories/PokedexEnrichmentRepository.swift` (protocollo + errori).
- Data: `Infrastructure/PokeAPI/` — `PokeAPIClient` (actor),
  `PokeAPIDTOs` (+ mapper puro), `PokeAPIResponseCache` (file/in-memory).
  Trasporto, clock e sleeper sono protocolli tipizzati iniettati: i test
  usano fake, nessuna rete live, nessuna closure parametrizzante.
- UI: `Features/Pokedex/PokedexEnrichmentSection.swift` +
  `PokedexEnrichmentViewModel.swift`; il repository arriva da
  `App/PokedexEnrichmentEnvironment.swift` (iniettato in `RootView` dal
  composition root), così tab Pokédex, ingresso da dettaglio carta e
  link evolutivi condividono client e cache. Nelle preview è `nil` e la
  sezione resta nascosta.
- Privacy: vedi `Docs/release/privacy-policy.md` (chiamate a
  `pokeapi.co`, nessun dato personale, cache sul dispositivo).

## Test

- Domain `PokedexEnrichmentTests`: risoluzione lingua/fallback, stadi
  lineari e ramificati, etichette varietà, tipi forma base.
- Data `PokeAPIClientTests`: decode con payload mock (Charizard),
  seconda apertura da cache senza rete, cache scaduta servita offline,
  404/dex non valido, spacing richieste, retry 429, catena mancante
  non fatale, cache su file e rifiuto chiavi con path traversal.
- App `PokedexEnrichmentViewModelTests`: successo, fallimento soft,
  repository assente, retry.

Offline species names use PokéAPI’s `pokemon_species_names.csv` (data snapshot aed0e7b8bd0f4a297fdc3dd9a3696037a7c203a5):
https://github.com/PokeAPI/pokeapi/blob/aed0e7b8bd0f4a297fdc3dd9a3696037a7c203a5/data/v2/csv/pokemon_species_names.csv
The names are indexed by National Pokédex number, separate from card names and print languages.
