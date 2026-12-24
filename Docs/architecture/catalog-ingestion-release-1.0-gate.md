# Gate de ingestion JP — release 1.0

Decisione del 24/12/2026: il catalogo è adeguato all'uso personale; integrare soltanto record con identità, regole, finiture e artwork verificati. Non aumentare artificialmente la copertura con record parziali o provider fittizi.

## PCG: quattro numeri reali, nessuna importazione automatica

Il roster TCGdex JA e i quattro dettagli HTTP 200 concordano sugli ID; il problema non è un set mancante. Tutti e quattro presentano `dexId:[384.1]`, non decodificabile dal DTO `[Int]?` e privo di semantica frazionaria documentata. Il [contratto Card](https://tcgdex.dev/reference/card) descrive ID National Pokédex, e il [modello Python ufficiale](https://github.com/tcgdex/python-sdk/blob/master/src/tcgdexsdk/models/Card.py) usa `List[int]`. Non arrotondare né troncare: assegnare 384 richiede identificazione/rettifica di fonte, non conversione numerica.

| ID esatto | SHA-256 payload (audit) | Altri blocchi di qualità |
|---|---|---|
| PCG2-067 | 675ea86271c803eda8253be720b50a3abc581269bb3b82556dd41179f71623d3 | Artwork assente; Stage1 incoerente con Rayquaza Star; varianti dichiarate normal con rarità Shiny rare |
| PCG6-043 | fa4929d2441b766ba3547c0366a0b77956e26337b9c3ed948f16fe86177be2c2 | Artwork assente; Holo Rare con varianti normal |
| PCG7-015 | eb78ba000ae9ff45e22c39f90b0aaa9d42aa1344084ec7230b45eca725bebb74 | Artwork assente; Holo Rare con varianti normal |
| PCG9-028 | 692507bc58def6e4453708e7b77c08be9196fd57ae39f557d4b6edebf46e4658 | Artwork assente; Holo Rare con varianti normal |

Tutti hanno testo di gioco anomalo (traduzione mista o non naturale). La [gallery PSA di Rayquaza](https://www.psacard.com/psasetregistry/tcg/pokemon-sets/rayquaza-master-set/imagegallery/493651) corrobora holo e i numeri, non un endpoint di artwork per le due tirature. Una modifica del DTO che nasconda il dato frazionario farebbe entrare record ancora errati nelle future sincronizzazioni. Richiesta a monte: correggere dati sorgente, specie, testo, rarità/finish e fornire riferimenti immagine per ciascuna stampa; verificare poi mapper esistente, non una patch ad hoc di quattro carte.

Riproduzione read-only delle evidenze del report precedente (dal checkout reale, senza rete):

```sh
python3 - <<'PY'
import hashlib, json
from pathlib import Path
p = Path('build/OvernightAudit/20261224/coverage')
audit = json.loads((p/'missing-card-detail-probes.json').read_text())
for result in audit['details']:
    e = result['evidence']
    raw = (p/'public-evidence'/e['file']).read_bytes()
    assert hashlib.sha256(raw).hexdigest() == e['sha256']
    card = json.loads(raw)
    assert card['id'] == result['provider_id'] and card['set']['id'] == result['code']
    print(card['id'], card.get('dexId'), card.get('image'), card.get('stage'),
          card.get('rarity'), [x.get('type') for x in card.get('variants_detailed', [])])
PY
```

Per aggiornare le evidenze seguire [Coverage audit](catalog-coverage-audit.md), con un nuovo checkpoint ignorato e limiti di richiesta esistenti.

## M7 Aura Seeker — roster verificato, ingestion da sviluppare

L'[archivio ufficiale](https://www.pokemon-card.com/ex/m7/) e [Limitless](https://limitlesstcg.com/cards/jp/M7) confermano 78 numeri base. Il [dettaglio 50856](https://www.pokemon-card.com/card-search/details.php/card/50856/regu/all) conferma M7 001/078, artwork esatto, illustratore, Pokédex No.069, tipo, HP e attacco. Il roster CardCorpus dichiara 114 numeri, 36 dei quali segreti non corroborati individualmente; text endpoint HTTP 404. Il catalogo TCGdex JA non include M7.

Riproduzione del controllo del publisher:

```sh
python3 scripts/audit-japanese-publisher-roster.py \
  --output-dir build/OvernightAudit/20261224/coverage/jp-live/reproducible \
  --product-label '拡張パック「ハドウシーカー」' --set-code M7 \
  --cardcorpus-set-id japanese/aura-seeker
```

Con il checkpoint conservato il comando è offline; con nuovo output e `--online` effettua la ricerca rispettando i limiti esistenti. Il sample non equivale a verifica gameplay di tutte le 78 carte. Il catalogo attuale usa solo i provider `tcgDex` e `malie`, il lettore snapshot accetta esclusivamente `tcgDex` nelle righe paper, e non esiste un adapter di gameplay del publisher. Un adapter ufficiale nuovo richiede un contratto di provenance, parsing testato per ogni categoria (Pokémon, trainer, energia), identificazione stabile senza collisioni con la futura fonte TCGdex, finiture e legalità verificate, più test dei cambi di lingua, ristampe e deck. Inserire oggi righe marcate TCGdex senza essere TCGdex introdurrebbe una regressione semantica. Non aggiungere un set vuoto o 78 schede finte per fare numero; rimandare alla 1.1 oppure al feed verificato TCGdex, mantenendo evidenza delle 36 rare candidate.

## Esito

Nessuna variazione al payload paper o al DB in questo passaggio. I quattro slot sono confermati ma non ancora candidati di importazione sicura. M7 resta una lacuna di copertura, non una lacuna dell'audit immagini del catalogo presente.
