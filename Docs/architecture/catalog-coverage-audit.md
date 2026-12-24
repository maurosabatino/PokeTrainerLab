# Audit di copertura del catalogo

L'audit non aggiorna il catalogo o il database. Confronta il bundle versionato, un
SQLite QA in sola lettura e roster pubblici esplicitamente restituiti dalle fonti.
Non leggere tabelle di collezione, account, mazzi, prezzi o backup privati. Gli ID
sintetici dell'import Dex non aumentano la copertura pubblica. Pocket ha chiave
separata e non aumenta il conteggio fisico.

## Esecuzione

Dalla root del repository, con Python 3 e percorso del database QA esplicito:

```sh
OUT=build/CatalogCoverageAudit/current
python3 scripts/test-audit-catalog-coverage.py
python3 scripts/audit-catalog-coverage.py \
  --db "$QA_DATABASE" --output-dir "$OUT" \
  --online --spacing 1.5 --english-alternates --detail-budget 100
```

Senza `--online`, nessuna rete. `--skip-details` verifica solo gli indici e non
consente affermazioni sulla copertura degli slot. I dettagli mancanti sono
verificati con budget massimo 200, senza immagini. Il processo è sequenziale e
riprende dallo stesso output path: ogni risposta è cache con SHA-256, anche gli
errori mantengono lo stato di verifica; per riprovare errori usare un nuovo
output directory. Su 403/429 la fonte viene sospesa per il resto dell'esecuzione.
Non aggirare blocchi o rate limit. Gli artefatti rimangono in `build/` ignorato.

La riconciliazione supplementare giapponese usa snapshot **già acquisiti e
verificati** dello storico CardCorpus e del publisher:

```sh
python3 scripts/audit-japanese-catalog-scope.py --output-dir "$OUT" \
  --publisher-cache build/Recovery/japanese-branding/cache \
  --cardcorpus-audit build/JapaneseEmptySets/audit.json
```

In assenza della cache, ricrearla tramite la pipeline di recovery documentata e
l'audit CardCorpus esistente; non sostituire i roster con supposizioni. La
selezione publisher confronta una label esatta, pagina i `hitCnt` e valida
l'identità del campione rispetto al codice stampato. Per esempio, un audit
riproducibile di un prodotto recente:

```sh
python3 scripts/audit-japanese-publisher-roster.py \
  --output-dir "$OUT/jp-live/reproducible" --online \
  --product-label '拡張パック「ハドウシーカー」' --set-code M7 \
  --cardcorpus-set-id japanese/aura-seeker
```

Sostituire titolo e codice per altri prodotti. L'audit pubblica solo metadata e
riferimenti, non immagini. Le liste ufficiali possono escludere rarità segrete;
la somma dichiarata da CardCorpus o la numerazione massima non prova tali slot.

Il confronto facoltativo con un export catalogo Dex autorizzato dell'utente
(non backup, non contenuti di collezione) resta locale e non contribuisce ai
dati dell'app:

```sh
python3 scripts/audit-dex-catalog.py --dex-cards "$DEX_CATALOG_ONLY" \
  --output-dir "$OUT/dex-catalog"
python3 scripts/report-catalog-coverage.py "$OUT"
```

Il report aggregato richiede le tre evidenze (fisico/Pocket, scope JP, DEX) alla
stessa revisione del catalogo. Non versionare dati grezzi Dex, cache, contenuti
del simulatore o immagini; sono output diagnostici rigenerabili.

## Semantica delle misure

- **Metadata set**, **roster ID base**, **righe finitura/stampa** e **numero
  stampato** sono conteggi distinti; metadata senza roster e roster senza
  metadata sono difetti diversi.
- `atLeastExpected` è una verifica di cardinalità, NON una prova di copertura.
- Un ID provider esplicito con numero normalizzato assente dal catalogo è uno
  slot mancante a livello di quella fonte. Il dettaglio effettivo e la sua
  accuratezza richiedono ulteriori controlli.
- Padding numerico, ID discordanti e collisioni sono candidati di riconciliazione;
  mai unire due stampe senza identità sufficiente. Fallback EN non fabbrica una
  stampa IT, edizione e lingua restano registrate.
- Risposta HTTP valida ma vuota, campo `cards` omesso, timeout/403/429/404 e
  assenza da indice hanno stati separati. Zero non verificato non è zero reale.
- Per JP, un prodotto publisher o CardCorpus (deck, box, tie-in, etc.) non implica
  una nuova espansione fisica. Verificare crosswalk prodotto/set/edizione/slot.
- Non mescolare roster Pocket con quelli fisici, anche quando i codici coincidono.

## Output

`manifest-counts.json` certifica checksum e cardinalità; `coverage.json` contiene
confronto per set con esatto denominatore, prove fonte e codici/alias candidati;
`paper-set-coverage.csv`, `pocket-set-coverage.csv`,
`japanese-product-candidates.csv` e `remediation-matrix.csv` sono per revisione
manuale e filtri. `provider-paper-rosters.json` conserva l'elenco pubblico dei
provider ID verificati. `public-evidence/requests.json` mappa URL/checksum/data e
stato; non confondere uno snapshot precedente con la disponibilità attuale.

Per verificare scope indipendente dal TCGdex anche su IT/EN, aggiungere (prima
del report aggregato):

```sh
python3 scripts/audit-international-catalog-scope.py \
  --output-dir "$OUT/international-scope" --online
```

Il feed CardCorpus è pinning a revisione pubblica. Il confronto usa codice e
release, o titolo localizzato esatto e release; assenza di match non è prova di
una stampa mancante. Per esempio Play! Prize Pack è un prodotto di distribuzione
con logo/finish sul numero del set base; si verifica la disponibilità delle
varianti sotto la stampa originale, non si duplica la carta in un nuovo archetipo.

Audit delle finiture Prize Pack sotto il printing originale (feed pinned IT,
nessuna immagine; fonte di confronto, non ingestion):

```sh
python3 scripts/audit-prize-pack-coverage.py --db "$QA_DATABASE" \
  --scope "$OUT/international-scope/international-scope.json" \
  --output-dir "$OUT/prize-packs" --online
```

Il matching richiede il pointer `picture.front.of` con relazione `original`,
identità set non ambigua e numero esatto. Le collisioni di base e artisti
discordanti restano separati. I token `play_pokemon_stamp` e
`stamp-player-rewards-program` sono un'ipotesi di corrispondenza da corroborare;
finish identico resta candidato, non prova dell'edizione. Le membership nelle
serie sono deduplicate rispetto alle tuple (original set, numero, stamp,
finish), mantenendo i conteggi delle associazioni distinti dalle stampe.
